import Foundation
import Combine
import CoreBluetooth

struct DiscoveredDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
}

enum LinkState: Equatable {
    case idle
    case scanning
    case connecting(String)
    case discovering(String)
    case ready(String)
    case reading(label: String, progress: Double)
    case failed(String)

    var text: String {
        switch self {
        case .idle:
            return "Nicht verbunden"
        case .scanning:
            return "Suche Geräte …"
        case .connecting(let name):
            return "Verbinde mit \(name) …"
        case .discovering(let name):
            return "Verbunden mit \(name); suche RACE-Dienst …"
        case .ready(let name):
            return "Verbunden mit \(name)"
        case .reading(let label, let progress):
            return "Leseprobe \(Int(progress * 100)) %: \(label)"
        case .failed(let message):
            return "Fehler: \(message)"
        }
    }

    var isConnectedOrBusy: Bool {
        switch self {
        case .connecting, .discovering, .ready, .reading:
            return true
        default:
            return false
        }
    }

    var isReady: Bool {
        if case .ready = self { return true }
        if case .reading = self { return true }
        return false
    }

    var failureMessage: String? {
        if case .failed(let message) = self { return message }
        return nil
    }
}

/// CoreBluetooth-Zugriff auf den Airoha-RACE-Dienst des JBL Tune 777NC.
/// Es werden ausschließlich die 30 Leseanfragen aus dem Leseplan gesendet.
/// Schreibbefehle an Einstellungen oder NV-Schlüssel gibt es hier nicht.
@MainActor
final class BluetoothManager: NSObject, ObservableObject {
    // Airoha RACE über BLE GATT (wie in der Leseprobe vom 21.12.2026)
    static let serviceUUID = CBUUID(string: "5052494D-2DAB-0341-6972-6F6861424C45")
    static let writeUUID = CBUUID(string: "43484152-2DAB-3241-6972-6F6861424C45")
    static let notifyUUID = CBUUID(string: "43484152-2DAB-3141-6972-6F6861424C45")

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning = false
    @Published var devices: [DiscoveredDevice] = []
    @Published var linkState: LinkState = .idle
    @Published var statusMessage = "Nicht verbunden. Tippe auf „Scan starten“, um nach dem Tune 777NC zu suchen."
    @Published var snapshot: DeviceSnapshot?
    @Published var progress: Double = 0
    @Published var currentRequestLabel = ""
    @Published var log: [String] = []

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var rxBuffer: [UInt8] = []
    private var sessionFrames: [(id: UInt16, payload: [UInt8], type: UInt8)] = []
    private var readTask: Task<Void, Never>?
    private var writeContinuation: CheckedContinuation<Void, Error>?
    private let core = CoreBridge.shared

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionShowPowerAlertKey: true]
        )
    }

    // MARK: Öffentliche Steuerung

    func startScan() {
        guard central.state == .poweredOn else {
            statusMessage = "Bluetooth ist nicht eingeschaltet (\(Self.stateText(central.state))). Bitte Bluetooth in den Einstellungen aktivieren."
            return
        }
        guard !linkState.isConnectedOrBusy else {
            statusMessage = "Es besteht bereits eine Verbindung. Bitte zuerst trennen."
            return
        }
        devices = []
        discoveredPeripherals = [:]
        isScanning = true
        linkState = .scanning
        statusMessage = "Suche nach Geräten mit „777“, „JBL“ oder „Tune“ im Namen …"
        appendLog("Scan gestartet.")
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        if isScanning {
            central.stopScan()
            isScanning = false
            appendLog("Scan gestoppt.")
        }
        if linkState == .scanning {
            linkState = .idle
        }
    }

    func connect(_ device: DiscoveredDevice) {
        guard let target = discoveredPeripherals[device.id] else {
            statusMessage = "Gerät ist nicht mehr in der Liste. Bitte erneut scannen."
            return
        }
        stopScan()
        readTask?.cancel()
        readTask = nil
        rxBuffer = []
        sessionFrames = []
        peripheral = target
        target.delegate = self
        linkState = .connecting(device.name)
        statusMessage = "Verbinde mit \(device.name) …"
        appendLog("Verbinde mit \(device.name) (\(device.id.uuidString.prefix(8))…).")
        central.connect(target, options: nil)
    }

    func disconnect() {
        readTask?.cancel()
        readTask = nil
        if let pending = writeContinuation {
            writeContinuation = nil
            pending.resume(throwing: CoreError.message("Verbindung getrennt."))
        }
        if let target = peripheral {
            central.cancelPeripheralConnection(target)
        }
        resetLink(message: "Verbindung getrennt.")
        appendLog("Verbindung getrennt.")
    }

    /// Startet den Leseplan erneut, ohne die Verbindung zu trennen.
    func restartReadPlan() {
        guard linkState.isReady else {
            statusMessage = "Für eine neue Leseprobe muss zuerst eine Verbindung zum RACE-Dienst bestehen."
            return
        }
        startReadPlan()
    }

    /// Lädt den eingebetteten Snapshot der Leseprobe vom 21.12.2026 (ohne Gerät).
    func loadSampleSnapshot() {
        do {
            snapshot = try core.sampleSnapshot()
            statusMessage = "Beispiel-Snapshot geladen: Leseprobe vom 21.12.2026, kein Live-Gerät."
            appendLog("Beispiel-Snapshot geladen (Evidenz 2026-12-21-readonly-ble.json).")
        } catch {
            statusMessage = "Beispiel-Snapshot konnte nicht geladen werden: \(error.localizedDescription)"
        }
    }

    // MARK: Verbindungszustand

    private func resetLink(message: String) {
        peripheral = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        rxBuffer = []
        sessionFrames = []
        progress = 0
        currentRequestLabel = ""
        linkState = .idle
        statusMessage = message
    }

    private func fail(_ message: String) {
        linkState = .failed(message)
        statusMessage = message
        appendLog("Fehler: \(message)")
    }

    // MARK: Leseprobe

    private func startReadPlan() {
        guard let target = peripheral, let write = writeCharacteristic else {
            fail("RACE-Schreibcharakteristik fehlt.")
            return
        }
        let plan = core.readPlan()
        guard !plan.isEmpty else {
            fail("Leseplan konnte nicht geladen werden.")
            return
        }
        readTask?.cancel()
        sessionFrames = []
        progress = 0
        let name = target.name ?? "Gerät"
        appendLog("Starte Leseprobe: \(plan.count) Leseanfragen, nur Lesebefehle.")
        readTask = Task { [weak self] in
            await self?.runReadPlan(plan: plan, peripheral: target, write: write, name: name)
        }
    }

    private func runReadPlan(plan: [ReadRequest], peripheral target: CBPeripheral, write: CBCharacteristic, name: String) async {
        var payloads: [String: [String]] = [:]
        var unanswered: [String] = []
        let started = Date()

        for (index, request) in plan.enumerated() {
            if Task.isCancelled { return }
            guard let frame = Self.data(fromHex: request.frameHex) else {
                unanswered.append(request.key)
                continue
            }
            currentRequestLabel = request.label
            linkState = .reading(label: request.label, progress: Double(index) / Double(plan.count))
            let cursor = sessionFrames.count
            do {
                try await writeWithResponse(target, write, frame)
            } catch {
                if Task.isCancelled { return }
                fail("Leseprobe abgebrochen: Leseanfrage „\(request.label)“ konnte nicht gesendet werden (\(error.localizedDescription)).")
                return
            }
            // Antworten (inkl. Indications) etwa 1,4 s sammeln, wie in der Python-Leseprobe.
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            if Task.isCancelled { return }

            let commandID = UInt16(request.cmdId, radix: 16) ?? 0
            let replies = sessionFrames[cursor...].filter {
                $0.id == commandID && ($0.type == 0x5B || $0.type == 0x5D)
            }
            payloads[request.key] = replies.map { Self.hex($0.payload) }
            if replies.isEmpty {
                unanswered.append(request.key)
            }
            progress = Double(index + 1) / Double(plan.count)
        }
        if Task.isCancelled { return }

        currentRequestLabel = ""
        do {
            var decoded = try core.decodePayloads(payloads, source: "live", capturedAt: Self.isoNow())
            if !unanswered.isEmpty {
                decoded.warnings.append("Ohne Antwort geblieben: \(unanswered.joined(separator: ", ")).")
            }
            snapshot = decoded
            let seconds = String(format: "%.0f", Date().timeIntervalSince(started))
            let answers = payloads.values.reduce(0) { $0 + $1.count }
            statusMessage = "Leseprobe fertig: \(plan.count) Leseanfragen in \(seconds) s gesendet, \(answers) Antworten empfangen. Keine Schreibzugriffe."
            appendLog("Leseplan abgeschlossen: \(plan.count) Anfragen, \(answers) Antworten.")
            linkState = .ready(name)
        } catch {
            fail("Antworten konnten nicht ausgewertet werden: \(error.localizedDescription)")
        }
    }

    private func writeWithResponse(_ target: CBPeripheral, _ characteristic: CBCharacteristic, _ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            writeContinuation = continuation
            target.writeValue(data, for: characteristic, type: .withResponse)
        }
    }

    // MARK: Rahmen-Parser (RACE: 05 Typ Länge(u16 LE) ID(u16 LE) Payload)

    private func parseFrames() {
        while true {
            let start = (0..<max(0, rxBuffer.count - 1)).first { index in
                rxBuffer[index] == 0x05 && [0x5A, 0x5B, 0x5C, 0x5D].contains(rxBuffer[index + 1])
            }
            guard let start = start else {
                rxBuffer = rxBuffer.last == 0x05 ? [0x05] : []
                return
            }
            if start > 0 {
                rxBuffer.removeFirst(start)
            }
            guard rxBuffer.count >= 6 else { return }
            let length = Int(rxBuffer[2]) | (Int(rxBuffer[3]) << 8)
            guard length >= 2, length <= 1100 else {
                rxBuffer.removeFirst()
                continue
            }
            guard rxBuffer.count >= 4 + length else { return }
            let commandID = UInt16(rxBuffer[4]) | (UInt16(rxBuffer[5]) << 8)
            let type = rxBuffer[1]
            let payload = Array(rxBuffer[6..<(4 + length)])
            rxBuffer.removeFirst(4 + length)
            sessionFrames.append((id: commandID, payload: payload, type: type))
            appendLog(String(format: "RX %02X %04X (%d B)", type, commandID, payload.count))
        }
    }

    // MARK: Hilfsfunktionen

    private func appendLog(_ line: String) {
        log.append("\(Self.timeStamp()) \(line)")
        if log.count > 250 {
            log.removeFirst(log.count - 250)
        }
    }

    static func data(fromHex hex: String) -> Data? {
        let digits = hex.filter { !$0.isWhitespace }
        guard digits.count % 2 == 0 else { return nil }
        var data = Data(capacity: digits.count / 2)
        var index = digits.startIndex
        while index < digits.endIndex {
            let next = digits.index(index, offsetBy: 2)
            guard let byte = UInt8(digits[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }

    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    static func isoNow() -> String {
        ISO8601DateFormatter().string(from: Date())
    }

    static func timeStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date())
    }

    static func stateText(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "eingeschaltet"
        case .poweredOff: return "ausgeschaltet"
        case .unauthorized: return "nicht erlaubt"
        case .unsupported: return "nicht unterstützt"
        case .resetting: return "wird zurückgesetzt"
        case .unknown: return "unbekannt"
        @unknown default: return "unbekannt"
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BluetoothManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.bluetoothState = state
            if state != .poweredOn {
                if self.isScanning {
                    central.stopScan()
                    self.isScanning = false
                }
                if self.linkState.isConnectedOrBusy {
                    if let pending = self.writeContinuation {
                        self.writeContinuation = nil
                        pending.resume(throwing: CoreError.message("Bluetooth wurde ausgeschaltet."))
                    }
                    self.readTask?.cancel()
                    self.readTask = nil
                    self.resetLink(message: "Bluetooth ist nicht eingeschaltet (\(Self.stateText(state))).")
                } else {
                    self.linkState = .idle
                    self.statusMessage = "Bluetooth ist nicht eingeschaltet (\(Self.stateText(state)))."
                }
            } else if case .idle = self.linkState {
                self.statusMessage = "Bluetooth ist bereit. Tippe auf „Scan starten“."
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advertisedName ?? ""
        let identifier = peripheral.identifier
        let rssiValue = RSSI.intValue
        let entry = DiscoveredDevice(
            id: identifier,
            name: name,
            rssi: rssiValue == 127 ? -100 : rssiValue
        )
        Task { @MainActor [weak self] in
            guard let self = self, self.isScanning else { return }
            let upper = name.uppercased()
            guard !name.isEmpty, upper.contains("777") || upper.contains("JBL") || upper.contains("TUNE") else { return }
            self.discoveredPeripherals[identifier] = peripheral
            if let index = self.devices.firstIndex(where: { $0.id == identifier }) {
                self.devices[index] = entry
            } else {
                self.devices.append(entry)
                self.appendLog("Gefunden: \(name) (RSSI \(entry.rssi))")
            }
            self.devices.sort { $0.rssi > $1.rssi }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let name = peripheral.name ?? "Gerät"
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.linkState = .discovering(name)
            self.statusMessage = "Verbunden. Suche RACE-Dienst \(Self.serviceUUID.uuidString.prefix(8))…"
            peripheral.delegate = self
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let reason = error?.localizedDescription ?? "unbekannter Fehler"
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.resetLink(message: "Verbindung fehlgeschlagen: \(reason)")
            self.linkState = .failed("Verbindung fehlgeschlagen: \(reason)")
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let identifier = peripheral.identifier
        let reason = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self = self, self.peripheral?.identifier == identifier else { return }
            if let pending = self.writeContinuation {
                self.writeContinuation = nil
                pending.resume(throwing: CoreError.message("Verbindung getrennt."))
            }
            self.readTask?.cancel()
            self.readTask = nil
            self.resetLink(message: reason.map { "Verbindung getrennt: \($0)" } ?? "Verbindung getrennt.")
            if let reason = reason {
                self.linkState = .failed("Verbindung getrennt: \(reason)")
            }
            self.appendLog("Verbindung getrennt.")
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BluetoothManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let errorText = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if let errorText = errorText {
                self.fail("Dienstsuche fehlgeschlagen: \(errorText)")
                self.central.cancelPeripheralConnection(peripheral)
                return
            }
            guard let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
                self.fail("RACE-Dienst nicht gefunden. Das Gerät bietet den Dienst evtl. nur über die klassische Verbindung an; Pairing/Notify kann unter iOS einen Systemdialog auslösen.")
                self.central.cancelPeripheralConnection(peripheral)
                return
            }
            self.appendLog("RACE-Dienst gefunden. Suche Charakteristiken …")
            peripheral.discoverCharacteristics([Self.writeUUID, Self.notifyUUID], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let errorText = error?.localizedDescription
        let characteristics = service.characteristics ?? []
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if let errorText = errorText {
                self.fail("Charakteristik-Suche fehlgeschlagen: \(errorText)")
                return
            }
            self.writeCharacteristic = characteristics.first { $0.uuid == Self.writeUUID }
            self.notifyCharacteristic = characteristics.first { $0.uuid == Self.notifyUUID }
            guard let notify = self.notifyCharacteristic else {
                self.fail("Notify-Charakteristik fehlt.")
                return
            }
            self.appendLog("Charakteristiken gefunden. Abonniere Notifications …")
            peripheral.setNotifyValue(true, for: notify)
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        let errorText = error?.localizedDescription
        let notifying = characteristic.isNotifying
        let name = peripheral.name ?? "Gerät"
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            if let errorText = errorText {
                self.fail("Notifications konnten nicht abonniert werden: \(errorText)")
                return
            }
            guard notifying else {
                self.fail("Notifications sind nicht aktiv.")
                return
            }
            guard self.writeCharacteristic != nil else {
                self.fail("Schreib-Charakteristik fehlt.")
                return
            }
            self.linkState = .ready(name)
            self.statusMessage = "Bereit. Leseplan mit 30 Leseanfragen startet …"
            self.appendLog("Notifications aktiv.")
            self.startReadPlan()
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let value = characteristic.value else { return }
        let bytes = [UInt8](value)
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.rxBuffer.append(contentsOf: bytes)
            self.parseFrames()
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didWriteValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        let errorText = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self = self, let pending = self.writeContinuation else { return }
            self.writeContinuation = nil
            if let errorText = errorText {
                pending.resume(throwing: CoreError.message(errorText))
            } else {
                pending.resume()
            }
        }
    }
}
