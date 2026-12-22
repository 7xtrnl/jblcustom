//! Airoha RACE-Framing und der feste Leseplan für den JBL Tune 777NC.
//!
//! Rahmen: `05 | Typ | Länge u16 LE (= ID + Payload) | ID u16 LE | Payload`.
//! Keine Checksumme. Typen: `5A` Befehl, `5B` Antwort, `5C` Befehl ohne Antwort,
//! `5D` Indication. Der Leseplan enthält ausschließlich die 30 Leseanfragen,
//! die am 21.12.2026 als Leseprobe beantwortet wurden. Keine Schreibbefehle.

use serde::Serialize;

pub const START: u8 = 0x05;
pub const TYPE_COMMAND: u8 = 0x5A;
pub const TYPE_RESPONSE: u8 = 0x5B;
pub const TYPE_COMMAND_NO_RESPONSE: u8 = 0x5C;
pub const TYPE_INDICATION: u8 = 0x5D;

pub const CMD_MMI_GET: u16 = 0x0901;
pub const CMD_MMI_SET: u16 = 0x0900;
pub const CMD_NV_READ: u16 = 0x0A00;
pub const CMD_CONFIG_GET: u16 = 0x2C83;
pub const CMD_FIRMWARE: u16 = 0x1C07;
pub const CMD_BATTERY: u16 = 0x0CD6;
pub const CMD_KEY_EVENT: u16 = 0x1101;
pub const CMD_BALANCE_GET: u16 = 0x0037;
pub const CMD_SAFE_SOUND_GET: u16 = 0x0014;

/// Maximale Rahmengröße, die der Parser akzeptiert (wie in der Python-Leseprobe).
pub const MAX_FRAME_LEN: usize = 1100;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RaceFrame {
    pub frame_type: u8,
    pub id: u16,
    pub payload: Vec<u8>,
}

impl RaceFrame {
    pub fn command(id: u16, payload: &[u8]) -> RaceFrame {
        RaceFrame {
            frame_type: TYPE_COMMAND,
            id,
            payload: payload.to_vec(),
        }
    }

    pub fn to_bytes(&self) -> Vec<u8> {
        let mut out = Vec::with_capacity(6 + self.payload.len());
        let len = (self.payload.len() + 2) as u16;
        out.push(START);
        out.push(self.frame_type);
        out.extend_from_slice(&len.to_le_bytes());
        out.extend_from_slice(&self.id.to_le_bytes());
        out.extend_from_slice(&self.payload);
        out
    }

    /// Antwort oder Indication (kein Befehl).
    pub fn is_answer(&self) -> bool {
        self.frame_type == TYPE_RESPONSE || self.frame_type == TYPE_INDICATION
    }
}

pub fn hex_to_bytes(text: &str) -> Option<Vec<u8>> {
    let digits: Vec<u8> = text
        .bytes()
        .filter(|b| !b.is_ascii_whitespace())
        .collect();
    if digits.len() % 2 != 0 {
        return None;
    }
    let mut out = Vec::with_capacity(digits.len() / 2);
    for pair in digits.chunks(2) {
        let hi = (pair[0] as char).to_digit(16)?;
        let lo = (pair[1] as char).to_digit(16)?;
        out.push(((hi << 4) | lo) as u8);
    }
    Some(out)
}

pub fn bytes_to_hex_upper(bytes: &[u8]) -> String {
    bytes
        .iter()
        .map(|b| format!("{:02X}", b))
        .collect::<Vec<_>>()
        .join(" ")
}

pub fn frame_bytes(id: u16, payload: &[u8]) -> Vec<u8> {
    RaceFrame::command(id, payload).to_bytes()
}

pub fn frame_hex(id: u16, payload: &[u8]) -> String {
    bytes_to_hex_upper(&frame_bytes(id, payload))
}

/// Parst so viele vollständige Rahmen wie möglich aus `buf`.
/// Unvollständige Rahmen bleiben in `buf`; Bytes vor einem Startbyte werden verworfen.
pub fn parse_frames(buf: &mut Vec<u8>) -> Vec<RaceFrame> {
    let mut out = Vec::new();
    loop {
        let start = (0..buf.len().saturating_sub(1))
            .find(|&i| buf[i] == START && is_frame_type(buf[i + 1]));
        let Some(start) = start else {
            // Ein einzelnes 0x05 am Ende behalten, falls der Typ noch kommt.
            if buf.last() == Some(&START) {
                let keep = vec![START];
                buf.clear();
                buf.extend_from_slice(&keep);
            } else {
                buf.clear();
            }
            break;
        };
        if start > 0 {
            buf.drain(..start);
        }
        if buf.len() < 6 {
            break;
        }
        let length = u16::from_le_bytes([buf[2], buf[3]]) as usize;
        if !(2..=MAX_FRAME_LEN).contains(&length) {
            buf.drain(..1);
            continue;
        }
        if buf.len() < 4 + length {
            break;
        }
        let id = u16::from_le_bytes([buf[4], buf[5]]);
        let payload = buf[6..4 + length].to_vec();
        out.push(RaceFrame {
            frame_type: buf[1],
            id,
            payload,
        });
        buf.drain(..4 + length);
    }
    out
}

fn is_frame_type(b: u8) -> bool {
    matches!(b, TYPE_COMMAND | TYPE_RESPONSE | TYPE_COMMAND_NO_RESPONSE | TYPE_INDICATION)
}

// ---------------------------------------------------------------------------
// Leseplan
// ---------------------------------------------------------------------------

#[derive(Serialize, Clone, Debug, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct ReadRequest {
    /// Schlüssel für den Decoder, z. B. "noise", "eqUi0".
    pub key: String,
    pub label: String,
    /// "identitaet" | "status" | "einstellungen" | "equalizer"
    pub group: String,
    /// RACE-Befehlskennung, 4 Hex-Ziffern, z. B. "0901".
    pub cmd_id: String,
    pub payload_hex: String,
    pub frame_hex: String,
    pub note: String,
}

fn nv_req(key: &str, label: &str, group: &str, nv_key: u16, length: u16, note: &str) -> ReadRequest {
    let payload = [
        (nv_key & 0xFF) as u8,
        (nv_key >> 8) as u8,
        (length & 0xFF) as u8,
        (length >> 8) as u8,
    ];
    mk_req(key, label, group, CMD_NV_READ, &payload, note)
}

fn mk_req(key: &str, label: &str, group: &str, cmd: u16, payload: &[u8], note: &str) -> ReadRequest {
    ReadRequest {
        key: key.to_string(),
        label: label.to_string(),
        group: group.to_string(),
        cmd_id: format!("{:04X}", cmd),
        payload_hex: bytes_to_hex_upper(payload),
        frame_hex: frame_hex(cmd, payload),
        note: note.to_string(),
    }
}

/// Die 30 dokumentierten Leseanfragen in der Reihenfolge der Leseprobe vom 21.12.2026.
pub fn read_plan() -> Vec<ReadRequest> {
    let mut plan = Vec::with_capacity(30);

    // Identität
    plan.push(nv_req(
        "chip",
        "Chip-Name (NV 1002)",
        "identitaet",
        0x1002,
        1000,
        "Text, am Gerät gelesen: AB1565_Headset (zählt zur SDK-Familie AB1568).",
    ));
    plan.push(nv_req(
        "nvdmVersion",
        "NVDM-Version (NV 1001)",
        "identitaet",
        0x1001,
        1,
        "Am Gerät gelesen: 3. Steuert die NV-Schlüsselbasis der PEQ (E4xx).",
    ));
    plan.push(nv_req(
        "model",
        "Modellname (NV 1003)",
        "identitaet",
        0x1003,
        100,
        "20 Bytes Präfix, dann 20 Bytes Modellcode. Am Gerät gelesen: 0ECB / 215D.",
    ));
    plan.push(mk_req(
        "firmware",
        "Firmware-Version (1C07)",
        "identitaet",
        CMD_FIRMWARE,
        &[0x00],
        "Antwort kommt als 5B (Status) und 5D (Rolle, Länge, Text).",
    ));
    plan.push(mk_req(
        "battery",
        "Batterie (0CD6)",
        "status",
        CMD_BATTERY,
        &[0x00],
        "Antwort kommt als 5B (Status) und 5D (Rolle, Prozent).",
    ));

    // Geräusche & Einstellungen
    plan.push(mk_req(
        "noise",
        "Geräuschmodus (0901/05)",
        "status",
        CMD_MMI_GET,
        &[0x05, 0x00],
        "Modul 5: Filter, ANC-Level (u16). Am Gerät gelesen: Filter 10 = TalkThru.",
    ));
    plan.push(mk_req(
        "aaLevel",
        "Ambient-Aware-Level (0901/07)",
        "status",
        CMD_MMI_GET,
        &[0x07, 0x00],
        "Modul 7: Ambient-Aware-Level (u16).",
    ));
    plan.push(mk_req(
        "autoOff",
        "Auto-Off (2C83/01)",
        "einstellungen",
        CMD_CONFIG_GET,
        &[0x01, 0x00],
        "Config 1: on u16, Sekunden u16 (am Gerät zweimal identisch: an, 1800 s).",
    ));
    plan.push(mk_req(
        "voiceAwareSwitch",
        "VoiceAware-Schalter (2C83/07)",
        "einstellungen",
        CMD_CONFIG_GET,
        &[0x07, 0x00],
        "Config 7: 1 = an.",
    ));
    plan.push(mk_req(
        "voiceAwareLevel",
        "VoiceAware-Stufe (2C83/06)",
        "einstellungen",
        CMD_CONFIG_GET,
        &[0x06, 0x00],
        "Config 6: Stufe u16 (1–3).",
    ));
    plan.push(mk_req(
        "prompts",
        "Sprachansagen (2C83/09)",
        "einstellungen",
        CMD_CONFIG_GET,
        &[0x09, 0x00],
        "Config 9: 0 = gesprochen, 255 = Töne.",
    ));
    plan.push(nv_req(
        "assistant",
        "Assistent (NV F2EA)",
        "einstellungen",
        0xF2EA,
        2,
        "Ein Byte: FF = Telefon, 01 = Google Assistant.",
    ));
    plan.push(mk_req(
        "smartAv",
        "Smart Audio & Video (1101 A9)",
        "einstellungen",
        CMD_KEY_EVENT,
        &[0xA9, 0x00],
        "Nur der Leseschlüssel A9 ist erlaubt. Daten: 2× u16, 2× u32.",
    ));
    plan.push(mk_req(
        "balance",
        "Balance (0037)",
        "einstellungen",
        CMD_BALANCE_GET,
        &[],
        "Antwort: Status, on, Stufe (84–116; 100 = Mitte = aus).",
    ));
    plan.push(mk_req(
        "safeSound",
        "SafeSound (0014)",
        "einstellungen",
        CMD_SAFE_SOUND_GET,
        &[],
        "Antwort: Status, 0/1.",
    ));

    // Equalizer
    plan.push(nv_req(
        "eqPath",
        "PEQ-Audiopfad (NV E401)",
        "equalizer",
        0xE401,
        1000,
        "Anzahl + Einträge (Art u16, Schlüssel u16); erster Eintrag mit Art 0 nennt den Subset-Schlüssel.",
    ));
    plan.push(nv_req(
        "eqSubset",
        "PEQ-Subset (NV E402)",
        "equalizer",
        0xE402,
        1000,
        "Gruppen mit Einträgen; Schlüssel E42C = Custom-Slot 0.",
    ));
    plan.push(mk_req(
        "eqRunning",
        "Laufende PEQ-Gruppe (0901/00)",
        "equalizer",
        CMD_MMI_GET,
        &[0x00, 0x00],
        "Modul 0: laufende Gruppe, 1-basiert (am Gerät: 3).",
    ));
    for slot in 0..4u16 {
        plan.push(nv_req(
            &format!("eqUi{slot}"),
            &format!("PEQ-UI-Daten Slot {slot} (NV {:04X})", 0xEF00 + slot),
            "equalizer",
            0xEF00 + slot,
            1000,
            "5 Kopfbytes, dann 10 Bänder × 18 Bytes (aktiv, Typ, Frequenz, Gain, Bandbreite, Q in Hundertsteln).",
        ));
    }
    for slot in 0..4u16 {
        plan.push(nv_req(
            &format!("eqExtra{slot}"),
            &format!("PEQ-Extra Slot {slot} (NV {:04X})", 0xEF10 + slot),
            "equalizer",
            0xEF10 + slot,
            1000,
            "Kategorie, Payload-ID, Samplerate (i32), Bandanzahl (u16), Master-Gain (i32, Hundertstel dB).",
        ));
    }
    for slot in 0..4u16 {
        plan.push(nv_req(
            &format!("eqPeak{slot}"),
            &format!("PEQ-Peak Slot {slot} (NV {:04X})", 0xEF20 + slot),
            "equalizer",
            0xEF20 + slot,
            1000,
            "Peak in Hundertsteln dB (i32); leer, wenn kein Slot belegt.",
        ));
    }

    debug_assert_eq!(plan.len(), 30);
    plan
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::Value;

    const EVIDENCE: &str = include_str!("../../evidence/2026-12-21-readonly-ble.json");

    #[test]
    fn frame_encoding_matches_evidence_first_tx() {
        let plan = read_plan();
        assert_eq!(plan[0].frame_hex, "05 5A 06 00 00 0A 02 10 E8 03");
        assert_eq!(plan[1].frame_hex, "05 5A 06 00 00 0A 01 10 01 00");
        assert_eq!(plan[2].frame_hex, "05 5A 06 00 00 0A 03 10 64 00");
        assert_eq!(plan[3].frame_hex, "05 5A 03 00 07 1C 00");
        assert_eq!(plan[4].frame_hex, "05 5A 03 00 D6 0C 00");
    }

    #[test]
    fn parse_frames_roundtrip_and_partial_feeds() {
        let frame = RaceFrame::command(0x0901, &[0x05, 0x00]);
        let bytes = frame.to_bytes();
        assert_eq!(
            bytes_to_hex_upper(&bytes),
            "05 5A 04 00 01 09 05 00"
        );
        // Komplett in einem Stück, mit Müll davor und Rahmen dahinter.
        let mut buf = vec![0xAA, 0xBB, 0x05, 0x00];
        buf.extend_from_slice(&bytes);
        buf.extend_from_slice(&bytes);
        let frames = parse_frames(&mut buf);
        assert_eq!(frames.len(), 2);
        assert_eq!(frames[0], frame);
        assert_eq!(frames[1], frame);
        assert!(buf.is_empty());

        // Byte für Byte einspeisen (GATT kann Rahmen teilen).
        let mut stream = Vec::new();
        let mut got = Vec::new();
        for b in bytes.iter().chain(bytes.iter()) {
            stream.push(*b);
            got.extend(parse_frames(&mut stream));
        }
        assert_eq!(got.len(), 2);
        assert_eq!(stream.len(), 0);

        // Unvollständiger Rahmen bleibt liegen.
        let mut partial = bytes[..4].to_vec();
        assert!(parse_frames(&mut partial).is_empty());
        assert_eq!(partial.len(), 4);
    }

    #[test]
    fn parse_frames_accepts_large_evidence_payload() {
        // Größter Rahmentyp der Leseprobe: 5B 0A00 mit 189 Byte Länge (Payload 187, beginnt mit Länge B9 00).
        let mut payload = vec![0u8; 187];
        payload[0] = 0xB9;
        payload[1] = 0x00;
        payload[6] = 0x01;
        let mut bytes = vec![START, TYPE_RESPONSE];
        bytes.extend_from_slice(&((payload.len() + 2) as u16).to_le_bytes());
        bytes.extend_from_slice(&0x0A00u16.to_le_bytes());
        bytes.extend_from_slice(&payload);
        assert_eq!(bytes[2], 0xBD);
        let mut buf = bytes;
        let frames = parse_frames(&mut buf);
        assert_eq!(frames.len(), 1);
        assert_eq!(frames[0].frame_type, TYPE_RESPONSE);
        assert_eq!(frames[0].id, 0x0A00);
        assert_eq!(frames[0].payload.len(), 187);
        assert_eq!(frames[0].payload[0], 0xB9);
        assert_eq!(frames[0].payload[6], 0x01);
        assert!(buf.is_empty());
    }

    #[test]
    fn small_invalid_length_is_skipped() {
        // Länge 1 ist ungültig → das führende 05 wird verworfen, danach ein gültiger Rahmen.
        let mut buf = vec![0x05, 0x5B, 0x01, 0x00, 0x00, 0x00];
        let valid = RaceFrame::command(0x0037, &[]).to_bytes();
        buf.extend_from_slice(&valid);
        let frames = parse_frames(&mut buf);
        assert_eq!(frames.len(), 1);
        assert_eq!(frames[0].id, 0x0037);
        assert!(buf.is_empty());
    }

    #[test]
    fn read_plan_has_30_requests_and_matches_evidence_tx_order() {
        let plan = read_plan();
        assert_eq!(plan.len(), 30);
        let mut keys: Vec<&str> = plan.iter().map(|r| r.key.as_str()).collect();
        keys.sort();
        keys.dedup();
        assert_eq!(keys.len(), 30);

        let evidence: Value = serde_json::from_str(EVIDENCE).unwrap();
        let transcript = evidence["transcript"].as_array().unwrap();
        assert_eq!(transcript.len(), 30);
        for (entry, req) in transcript.iter().zip(plan.iter()) {
            let tx = entry["tx"].as_str().unwrap();
            let tx_norm = bytes_to_hex_upper(&hex_to_bytes(tx).unwrap());
            assert_eq!(tx_norm, req.frame_hex, "Leseanfrage {} weicht ab ({})", req.key, entry["label"]);
            assert_eq!(&entry["label"].as_str().unwrap(), &label_for(&req.key));
        }
    }

    fn label_for(key: &str) -> String {
        match key {
            "chip" => "chip name (NV 1002)".to_string(),
            "nvdmVersion" => "nvdm version (NV 1001)".to_string(),
            "model" => "model name (NV 1003)".to_string(),
            "firmware" => "firmware (1C07)".to_string(),
            "battery" => "battery (0CD6 00)".to_string(),
            "noise" => "noise mode (0901/05)".to_string(),
            "aaLevel" => "AA level (0901/07)".to_string(),
            "autoOff" => "auto-off (2C83/01)".to_string(),
            "voiceAwareSwitch" => "VoiceAware switch (2C83/07)".to_string(),
            "voiceAwareLevel" => "VoiceAware level (2C83/06)".to_string(),
            "prompts" => "voice prompts (2C83/09)".to_string(),
            "assistant" => "assistant (NV F2EA)".to_string(),
            "smartAv" => "smart A/V (1101 A9)".to_string(),
            "balance" => "balance (0037)".to_string(),
            "safeSound" => "SafeSound (0014)".to_string(),
            "eqPath" => "PEQ audio path (E401)".to_string(),
            "eqSubset" => "PEQ subset (NV E402)".to_string(),
            "eqRunning" => "running PEQ group (0901/00)".to_string(),
            other => {
                if let Some(slot) = other.strip_prefix("eqUi") {
                    format!("PEQ UI data slot {slot} (NV EF0{slot})")
                } else if let Some(slot) = other.strip_prefix("eqExtra") {
                    format!("PEQ UI extra slot {slot} (NV EF1{slot})")
                } else if let Some(slot) = other.strip_prefix("eqPeak") {
                    format!("PEQ UI peak slot {slot} (NV EF2{slot})")
                } else {
                    other.to_string()
                }
            }
        }
    }

    #[test]
    fn read_plan_contains_only_read_commands() {
        for req in read_plan() {
            let cmd = u16::from_str_radix(&req.cmd_id, 16).unwrap();
            assert!(
                matches!(
                    cmd,
                    CMD_MMI_GET
                        | CMD_NV_READ
                        | CMD_CONFIG_GET
                        | CMD_FIRMWARE
                        | CMD_BATTERY
                        | CMD_KEY_EVENT
                        | CMD_BALANCE_GET
                        | CMD_SAFE_SOUND_GET
                ),
                "unerwarteter Befehl {} in Leseanfrage {}",
                req.cmd_id,
                req.key
            );
            if cmd == CMD_KEY_EVENT {
                assert_eq!(req.payload_hex, "A9 00", "nur Smart-A/V-Lesen ist erlaubt");
            }
        }
    }
}
