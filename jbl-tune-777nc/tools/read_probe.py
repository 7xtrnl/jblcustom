"""Read-only Airoha RACE probe for the JBL Tune 777NC (BLE GATT).

Only an explicit allowlist of 30 documented READ requests is sent.
No setting writes, no NV writes, no firmware, no reset, no pairing changes.

Requirements: Python 3.10+ and bleak (pip install bleak).
Usage:        python read_probe.py [BLE-ADDRESS]
Output:       ../evidence/ble-read-<timestamp>.json (next to this script's folder)
"""
from __future__ import annotations

import asyncio
import datetime as dt
import json
import os
import struct
import sys
from pathlib import Path

from bleak import BleakClient, BleakScanner

SERVICE = "5052494d-2dab-0341-6972-6f6861424c45"
TX = "43484152-2dab-3241-6972-6f6861424c45"  # write commands to device
RX = "43484152-2dab-3141-6972-6f6861424c45"  # notifications from device

READ_ONLY_IDS = {
    0x0901: "MMI_GET (module read)",
    0x0A00: "NV key read",
    0x1C07: "firmware version read",
    0x0CD6: "battery read",
    0x2C83: "config read",
    0x1101: "key-event read (only A9 00 allowed)",
    0x0037: "balance read",
    0x0014: "SafeSound read",
}

# Documented read-only modules / keys used in this investigation.
MMI_READ_MODULES = {0, 5, 7}
CONFIG_READ_MODULES = {1, 6, 7, 9}
NV_READ_KEYS = {
    0x1002: 1000,  # chip name
    0x1003: 100,   # model name
    0x1001: 1,     # nvdm version
    0xF2EA: 2,     # voice assistant
    0xE401: 1000,  # PEQ audio path
    0xE402: 1000,  # PEQ subset
    0xEF00: 1000,  # PEQ UI data slot 0..3
    0xEF01: 1000,
    0xEF02: 1000,
    0xEF03: 1000,
    0xEF10: 1000,  # PEQ UI extra slot 0..3
    0xEF11: 1000,
    0xEF12: 1000,
    0xEF13: 1000,
    0xEF20: 1000,  # PEQ UI peak slot 0..3
    0xEF21: 1000,
    0xEF22: 1000,
    0xEF23: 1000,
}


def hexs(b: bytes | bytearray | None) -> str:
    return "" if b is None else bytes(b).hex(" ")


def build_race(cmd_id: int, payload: bytes = b"") -> bytes:
    return bytes([0x05, 0x5A]) + struct.pack("<H", len(payload) + 2) + struct.pack("<H", cmd_id) + payload


def parse_race_frames(buf: bytearray) -> list[dict]:
    out = []
    while True:
        start = None
        for i in range(len(buf) - 1):
            if buf[i] == 0x05 and buf[i + 1] in (0x5A, 0x5B, 0x5C, 0x5D):
                start = i
                break
        if start is None:
            if buf and buf[-1] == 0x05:
                del buf[:-1]
            else:
                buf.clear()
            break
        if start:
            del buf[:start]
        if len(buf) < 6:
            break
        length = struct.unpack_from("<H", buf, 2)[0]
        if length < 2 or length > 1100:
            del buf[:1]
            continue
        if len(buf) < 4 + length:
            break
        cmd_id = struct.unpack_from("<H", buf, 4)[0]
        payload = bytes(buf[6:4 + length])
        out.append({"type": buf[1], "id": cmd_id, "payload": payload})
        del buf[:4 + length]
    return out


def read_request(kind: str, arg: int) -> tuple[int, bytes]:
    if kind == "mmi":
        if arg not in MMI_READ_MODULES:
            raise ValueError("MMI module not in read allowlist")
        return 0x0901, struct.pack("<H", arg)
    if kind == "config":
        if arg not in CONFIG_READ_MODULES:
            raise ValueError("config module not in read allowlist")
        return 0x2C83, struct.pack("<H", arg)
    if kind == "nv":
        if arg not in NV_READ_KEYS:
            raise ValueError("NV key not in read allowlist")
        return 0x0A00, struct.pack("<H", arg) + struct.pack("<H", NV_READ_KEYS[arg])
    if kind == "firmware":
        return 0x1C07, b"\x00"
    if kind == "battery":
        return 0x0CD6, b"\x00"
    if kind == "smart_av":
        return 0x1101, b"\xa9\x00"
    if kind == "balance":
        return 0x0037, b""
    if kind == "safe_sound":
        return 0x0014, b""
    raise ValueError(f"unknown request kind {kind}")


def frame_hex(f: dict) -> str:
    return hexs(bytes([f["type"]]) + struct.pack("<H", len(f["payload"]) + 2) + struct.pack("<H", f["id"]) + f["payload"])


class Probe:
    def __init__(self, client: BleakClient):
        self.client = client
        self.buf = bytearray()
        self.frames: list[dict] = []
        self.log: list[dict] = []
        self.event = asyncio.Event()

    def on_notify(self, _sender, data: bytearray):
        self.buf.extend(data)
        for f in parse_race_frames(self.buf):
            f["rx_time"] = dt.datetime.now().isoformat(timespec="milliseconds")
            self.frames.append(f)
            self.event.set()

    async def request(self, label: str, kind: str, arg: int = 0, timeout: float = 1.4) -> list[dict]:
        cmd_id, payload = read_request(kind, arg)
        if cmd_id not in READ_ONLY_IDS:
            raise RuntimeError("refusing non-read command")
        if cmd_id == 0x1101 and payload != b"\xa9\x00":
            raise RuntimeError("refusing key event other than smart A/V read")
        frame = build_race(cmd_id, payload)
        start_idx = len(self.frames)
        tx_time = dt.datetime.now().isoformat(timespec="milliseconds")
        await self.client.write_gatt_char(TX, frame, response=True)
        loop = asyncio.get_running_loop()
        deadline = loop.time() + timeout
        while True:
            remaining = deadline - loop.time()
            if remaining <= 0:
                break
            self.event.clear()
            try:
                await asyncio.wait_for(self.event.wait(), timeout=remaining)
            except asyncio.TimeoutError:
                pass
        matching = [f for f in self.frames[start_idx:] if f["id"] == cmd_id]
        self.log.append({
            "label": label,
            "tx": hexs(frame),
            "replies": [{"type": hex(f["type"]), "id": f"0x{f['id']:04x}", "payload": hexs(f["payload"]), "frame": frame_hex(f), "rx_time": f["rx_time"]} for f in matching],
            "tx_time": tx_time,
            "all_other_ids": sorted({f"0x{f['id']:04x}" for f in self.frames[start_idx:] if f["id"] != cmd_id}),
        })
        return matching


def payloads_after_status(frames: list[dict]) -> list[bytes]:
    """Return data parts of successful response/indication frames. For ordinary replies data = payload[1:]."""
    out = []
    for f in frames:
        if f["type"] in (0x5B, 0x5D) and f["payload"]:
            out.append(f["payload"])
    return out


async def main() -> None:
    evidence_dir = Path(__file__).resolve().parent.parent / "evidence"
    evidence_dir.mkdir(parents=True, exist_ok=True)
    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S")
    evidence_path = evidence_dir / f"ble-read-{stamp}.json"

    target = None
    if len(sys.argv) > 1:
        target = await BleakScanner.find_device_by_address(sys.argv[1], timeout=6.0)
        if target is None:
            from bleak.backends.device import BLEDevice
            target = BLEDevice(sys.argv[1], "JBL Tune 777NC", None)
        print(f"Using address {target.address}", flush=True)
    else:
        print("Scanning for JBL Tune 777NC-LE ...", flush=True)
        devices = await BleakScanner.discover(timeout=6.0, return_adv=True)
        for address, (device, adv) in sorted(devices.items(), key=lambda kv: (kv[1][1].rssi or -999), reverse=True):
            name = device.name or adv.local_name or ""
            if "777NC-LE" in name.upper():
                target = device
                print(f"Found {address} name={name!r} rssi={adv.rssi}", flush=True)
                break
    if target is None:
        print("JBL Tune 777NC-LE not found")
        sys.exit(2)

    result: dict = {"generated_at": dt.datetime.now().isoformat(), "transport": "BLE GATT (Airoha RACE)", "read_only": True, "target": target.address}
    async with BleakClient(target, timeout=20.0) as client:
        print(f"Connected: {client.is_connected}; MTU={getattr(client, 'mtu_size', '?')}", flush=True)
        probe = Probe(client)
        await client.start_notify(RX, probe.on_notify)
        await asyncio.sleep(1.0)
        result["initial_indications"] = [{"type": hex(f["type"]), "id": f"0x{f['id']:04x}", "payload": hexs(f["payload"])} for f in probe.frames]

        async def do(label, kind, arg=0, timeout=1.4):
            replies = await probe.request(label, kind, arg, timeout)
            if replies:
                print(f"{label:<30} -> " + " | ".join(f"{hex(r['type'])} {r['id']:04x} [{hexs(r['payload'])}]" for r in replies), flush=True)
            else:
                print(f"{label:<30} -> (no reply)", flush=True)
            return replies

        # 1) Identity.
        chip = await do("chip name (NV 1002)", "nv", 0x1002)
        for r in chip:
            raw = r["payload"]
            if len(raw) >= 2:
                n = struct.unpack_from("<H", raw, 0)[0]
                text = raw[2:2 + min(n, len(raw) - 2)].decode("utf-8", "replace").strip("\x00 ")
                if text:
                    print(f"  chip = {text!r}", flush=True)
                    result["chip"] = text
        await do("nvdm version (NV 1001)", "nv", 0x1001)
        model = await do("model name (NV 1003)", "nv", 0x1003)
        for r in model:
            raw = r["payload"]
            if len(raw) >= 2:
                n = struct.unpack_from("<H", raw, 0)[0]
                data = raw[2:2 + min(n, len(raw) - 2)]
                if len(data) >= 40:
                    print(f"  model name field = {data[20:40].decode('utf-8','replace').strip(chr(0)+' ')!r}", flush=True)
                    result["model_name_field"] = data[20:40].decode("utf-8", "replace").strip("\x00 ")

        # 2) Firmware, battery, noise mode, levels.
        fw = await do("firmware (1C07)", "firmware")
        for r in fw:
            d = r["payload"][1:]
            if len(d) >= 3 and d[0] == 0:
                n = d[1]
                if 1 <= n <= 40 and len(d) >= 2 + n:
                    text = d[2:2 + n].decode("ascii", "replace").strip()
                    print(f"  firmware = {text!r}", flush=True)
                    result["firmware"] = text
        bat = await do("battery (0CD6 00)", "battery")
        for r in bat:
            d = r["payload"][1:]
            if len(d) >= 2:
                print(f"  battery role={d[0]} level={d[1]}", flush=True)
                result["battery"] = {"role": d[0], "percent": d[1]}
        await do("noise mode (0901/05)", "mmi", 5)
        await do("AA level (0901/07)", "mmi", 7)

        # 3) Documented settings reads for 777NC.
        await do("auto-off (2C83/01)", "config", 1)
        await do("VoiceAware switch (2C83/07)", "config", 7)
        await do("VoiceAware level (2C83/06)", "config", 6)
        await do("voice prompts (2C83/09)", "config", 9)
        await do("assistant (NV F2EA)", "nv", 0xF2EA)
        await do("smart A/V (1101 A9)", "smart_av")
        await do("balance (0037)", "balance")
        await do("SafeSound (0014)", "safe_sound")

        # 4) EQ read path: audio path -> subset -> running group -> custom UI data.
        path = await do("PEQ audio path (E401)", "nv", 0xE401)
        subset_key = 0xE402
        for r in path:
            raw = r["payload"]
            if len(raw) >= 2:
                n = struct.unpack_from("<H", raw, 0)[0]
                d = raw[2:2 + min(n, len(raw) - 2)]
                if len(d) >= 2:
                    count = struct.unpack_from("<H", d, 0)[0]
                    print(f"  audio path data ({len(d)} B): {hexs(d[:80])}; count={count}", flush=True)
                    for i in range(count):
                        at = i * 4
                        if at + 5 < len(d):
                            key = struct.unpack_from("<H", d, at + 4)[0]
                            print(f"    entry {i}: bytes={hexs(d[at:at+6])} key=0x{key:04x}", flush=True)
                            if 0xE402 <= key < 0xE600 and struct.unpack_from("<H", d, at + 2)[0] == 0:
                                subset_key = key
        if subset_key in NV_READ_KEYS:
            subset = await do(f"PEQ subset (NV {subset_key:04X})", "nv", subset_key)
            for r in subset:
                raw = r["payload"]
                if len(raw) >= 2:
                    n = struct.unpack_from("<H", raw, 0)[0]
                    d = raw[2:2 + min(n, len(raw) - 2)]
                    if len(d) >= 2:
                        count = struct.unpack_from("<H", d, 0)[0]
                        print(f"  subset data ({len(d)} B): {hexs(d[:120])}; groups={count}", flush=True)
                        at = 2
                        for i in range(count):
                            if at + 6 > len(d):
                                break
                            nent = struct.unpack_from("<H", d, at)[0]
                            key = struct.unpack_from("<H", d, at + 4)[0]
                            print(f"    group {i+1}: entries={nent} coef_key=0x{key:04x}", flush=True)
                            at += nent * 4 + 2
        group = await do("running PEQ group (0901/00)", "mmi", 0)
        for r in group:
            if len(r["payload"]) >= 4:
                print(f"  running group (1-based) = {r['payload'][3]}", flush=True)
        # Read the four custom slots (all documented NV reads, no writes).
        for base, name in ((0xEF00, "UI data"), (0xEF10, "UI extra"), (0xEF20, "UI peak")):
            for slot in range(4):
                reps = await do(f"PEQ {name} slot {slot} (NV {base + slot:04X})", "nv", base + slot, timeout=0.9)
                for r in reps:
                    raw = r["payload"]
                    if len(raw) >= 2 and (name != "UI data" or len(raw) > 10):
                        n = struct.unpack_from("<H", raw, 0)[0]
                        d = raw[2:2 + min(n, len(raw) - 2)]
                        print(f"    {name} slot {slot}: {len(d)} B {hexs(d[:100])}", flush=True)

        await asyncio.sleep(0.3)
        await client.stop_notify(RX)
        result["transcript"] = probe.log
        result["all_notifications"] = [{"type": hex(f["type"]), "id": f"0x{f['id']:04x}", "payload": hexs(f["payload"]), "rx_time": f["rx_time"]} for f in probe.frames]
    evidence_path.write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Saved: {evidence_path}")
    print("READ-ONLY probe finished.")


if __name__ == "__main__":
    asyncio.run(main())
