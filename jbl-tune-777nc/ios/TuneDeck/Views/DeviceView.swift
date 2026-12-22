import SwiftUI

struct DeviceView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var bluetooth: BluetoothManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                connectionCard
                if bluetooth.isScanning || !bluetooth.devices.isEmpty {
                    devicesCard
                }
                if let snapshot = bluetooth.snapshot {
                    identityCard(snapshot)
                    settingsCard(snapshot)
                    eqCard(snapshot)
                    if !snapshot.warnings.isEmpty {
                        warningsCard(snapshot.warnings)
                    }
                    if !snapshot.missing.isEmpty {
                        missingCard(snapshot.missing)
                    }
                } else {
                    Card {
                        Text("Noch kein Gerätestand. Verbinde dich mit dem Tune 777NC (Leseprobe) oder lade den Beispiel-Snapshot der Leseprobe vom 21.12.2026.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                logCard
                FootnoteText("Nur Leseanfragen (30): Identität, Status, Einstellungen und EQ-Befund. Keine Schreibzugriffe, keine NV-Schreibbefehle, kein Firmware-Flash, kein Reset.")
            }
            .padding(16)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Gerät & Diagnose")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Verbindung

    private var connectionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Verbindung")
                Text(bluetooth.linkState.text)
                    .font(.subheadline.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Text(bluetooth.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if case .reading(let label, let progress) = bluetooth.linkState {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: progress)
                            .tint(Theme.mint)
                        Text("Leseanfrage: \(label)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if !bluetooth.isScanning && !bluetooth.linkState.isConnectedOrBusy {
                    Button {
                        bluetooth.startScan()
                    } label: {
                        Label("Scan starten", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.mint.opacity(0.9))
                    .foregroundStyle(Color.black)
                }

                if bluetooth.isScanning {
                    Button {
                        bluetooth.stopScan()
                    } label: {
                        Label("Scan stoppen", systemImage: "stop.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                if bluetooth.linkState.isReady {
                    Button {
                        bluetooth.restartReadPlan()
                    } label: {
                        Label("Leseprobe erneut starten", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                if bluetooth.linkState.isConnectedOrBusy {
                    Button(role: .destructive) {
                        bluetooth.disconnect()
                    } label: {
                        Label("Trennen", systemImage: "xmark.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                if let failure = bluetooth.linkState.failureMessage {
                    Text(failure)
                        .font(.caption)
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    app.loadSampleSnapshot()
                } label: {
                    Label("Beispiel-Snapshot laden", systemImage: "tray.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                FootnoteText("CoreBluetooth zeigt unter iOS keine BLE-Adresse, sondern eine UUID. Der Scan filtert auf Namen mit „777“, „JBL“ oder „Tune“. Der RACE-Dienst muss vom Gerät angeboten werden; das ist auf dem iPhone noch nicht getestet. Pairing oder Notify kann einen iOS-Systemdialog auslösen.")
            }
        }
    }

    private var devicesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Gefundene Geräte")
                if bluetooth.devices.isEmpty {
                    Text("Suche läuft … Gerät in der Nähe einschalten und ggf. kurz verbinden.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(bluetooth.devices) { device in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.subheadline.weight(.medium))
                            Text("RSSI \(device.rssi) dBm · \(device.id.uuidString.prefix(8))…")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button("Verbinden") {
                            bluetooth.connect(device)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    // MARK: Snapshot-Karten

    private func identityCard(_ s: DeviceSnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Identität & Status")
                InfoRow(label: "Quelle", value: Fmt.source(s.source))
                if !s.capturedAt.isEmpty {
                    InfoRow(label: "Erfasst", value: s.capturedAt)
                }
                InfoRow(label: "Chip", value: s.chip ?? "nicht gelesen")
                InfoRow(label: "SDK-Familie", value: s.chipFamily ?? "unbekannt")
                InfoRow(label: "NVDM-Version", value: s.nvdmVersion.map { String($0) } ?? "nicht gelesen")
                InfoRow(label: "Modellpräfix", value: s.modelPrefix ?? "nicht gelesen")
                InfoRow(label: "Modellfeld", value: s.modelNameField ?? "nicht gelesen")
                InfoRow(label: "Firmware", value: s.firmware ?? "nicht gelesen")
                InfoRow(label: "Batterie", value: batteryText(s))
            }
        }
    }

    private func batteryText(_ s: DeviceSnapshot) -> String {
        guard let percent = s.batteryPercent else { return "nicht gelesen" }
        if let role = s.batteryRole {
            return "\(percent) % (Rolle \(role))"
        }
        return "\(percent) %"
    }

    private func settingsCard(_ s: DeviceSnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Geräusche & Einstellungen")
                InfoRow(label: "Geräuschmodus", value: s.noise.map { "\($0.labelText) (Filter \($0.filter))" } ?? "nicht gelesen")
                InfoRow(label: "ANC-Level", value: s.noise?.ancLevel.map { String($0) } ?? "nicht gelesen")
                InfoRow(label: "Ambient-Aware-Level", value: s.aaLevel.map { String($0) } ?? "nicht gelesen")
                InfoRow(label: "Auto-Off", value: s.autoOff.map { "\(Fmt.onOff($0.enabled)), \($0.minutes) min (\($0.seconds) s)" } ?? "nicht gelesen")
                InfoRow(label: "VoiceAware", value: s.voiceAware.map { "\(Fmt.onOff($0.enabled)), \($0.levelLabel)" } ?? "nicht gelesen")
                InfoRow(label: "Sprachansagen", value: s.prompts.map { "\($0.label) (Wert \($0.raw))" } ?? "nicht gelesen")
                InfoRow(label: "Assistent", value: s.assistant.map { "\($0.label) (0x\(String(format: "%02X", $0.raw)))" } ?? "nicht gelesen")
                InfoRow(label: "Smart Audio & Video", value: s.smartAv.map { "\($0.profileLabel) [\($0.aac), \($0.sbc), \($0.latency1), \($0.latency2)]" } ?? "nicht gelesen")
                InfoRow(label: "Balance", value: s.balance.map { "\($0.label), \(Fmt.onOff($0.on))" } ?? "nicht gelesen")
                InfoRow(label: "SafeSound", value: s.safeSound.map { Fmt.onOff($0) } ?? "nicht gelesen")
            }
        }
    }

    private func eqCard(_ s: DeviceSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "EQ-Befund (PEQ)")
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    InfoRow(label: "Audiopfad", value: eqPathText(s))
                    InfoRow(label: "Subset-Schlüssel", value: s.eq.subsetKey ?? "nicht gelesen")
                    InfoRow(label: "Laufende Gruppe", value: runningText(s))
                    if s.eq.groups.isEmpty {
                        Text("Keine Subset-Gruppen gelesen.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Divider().opacity(0.3)
                        ForEach(s.eq.groups) { group in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Gruppe \(group.index): \(group.recordKey) · \(groupKindText(group))")
                                    .font(.caption.weight(.medium))
                                Text("Einträge: " + group.entries.map { "\($0.key) (Art \($0.kind))" }.joined(separator: ", "))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
            ForEach(s.eq.customSlots) { slot in
                SlotCard(slot: slot)
            }
        }
    }

    private func eqPathText(_ s: DeviceSnapshot) -> String {
        guard let key = s.eq.audioPathKey else { return "nicht gelesen" }
        let entries = s.eq.audioPathEntries.map { "\($0.key) (Art \($0.kind))" }.joined(separator: ", ")
        return entries.isEmpty ? key : "\(key) → \(entries)"
    }

    private func runningText(_ s: DeviceSnapshot) -> String {
        guard let group = s.eq.runningGroup else { return "nicht gelesen" }
        if let slot = s.eq.runningCustomSlot {
            return "Gruppe \(group) = Custom-Slot \(slot)"
        }
        return "Gruppe \(group) (Preset)"
    }

    private func groupKindText(_ group: EqGroup) -> String {
        if let slot = group.customSlot {
            return "Custom-Slot \(slot)"
        }
        return "Preset (Kategorie \(group.category))"
    }

    private func warningsCard(_ warnings: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Hinweise zur Einordnung")
            ForEach(Array(warnings.enumerated()), id: \.offset) { _, warning in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Theme.warn)
                        .font(.caption)
                    Text(warning)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.warn.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func missingCard(_ missing: [String]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Nicht beantwortet (\(missing.count))")
                Text(missing.joined(separator: ", "))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Protokoll

    private var logCard: some View {
        Card {
            DisclosureGroup("Protokoll (\(bluetooth.log.count) Einträge)") {
                VStack(alignment: .leading, spacing: 4) {
                    if bluetooth.log.isEmpty {
                        Text("Noch keine Einträge.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(bluetooth.log.indices.reversed(), id: \.self) { index in
                        Text(bluetooth.log[index])
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 8)
            }
            .tint(Theme.mint)
        }
    }
}

private struct SlotCard: View {
    let slot: CustomSlot

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Slot \(slot.slot)")
                        .font(.subheadline.weight(.semibold))
                    if slot.active {
                        Pill(text: "AKTIV")
                    }
                    if slot.listedInSubset {
                        Pill(text: "IM SUBSET", color: Theme.muted)
                    } else {
                        Pill(text: "NICHT IM SUBSET", color: Theme.warn)
                    }
                    Spacer(minLength: 0)
                }
                InfoRow(label: "Kategorie", value: slot.categoryLabel)
                if let extra = slot.extra {
                    InfoRow(
                        label: "Extra",
                        value: "Payload \(extra.payloadId) · \(extra.sampleRateHz) Hz · \(extra.bandCount) Bänder · Master \(Fmt.gain(extra.masterGainDb))"
                    )
                }
                InfoRow(label: "Peak", value: slot.peakDb.map { Fmt.db2($0) } ?? "leer")
                InfoRow(label: "Rescale-Flag", value: slot.rescaleFlag.map { String($0) } ?? "nicht gelesen")

                if slot.bands.isEmpty {
                    Text("Keine UI-Banddaten gelesen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Divider().opacity(0.3)
                    ForEach(slot.bands) { band in
                        HStack(spacing: 6) {
                            Text(Fmt.freq(band.frequencyHz))
                                .frame(width: 62, alignment: .leading)
                            Text(band.enabled ? "an" : "aus")
                                .foregroundStyle(band.enabled ? Theme.mint : Color.white.opacity(0.5))
                                .frame(width: 32, alignment: .leading)
                            Text(Fmt.gain(band.gainDb))
                                .frame(width: 70, alignment: .trailing)
                            Text("Q \(Fmt.q(band.q))")
                                .foregroundStyle(.secondary)
                                .frame(width: 60, alignment: .trailing)
                        }
                        .font(.caption.monospacedDigit())
                        .opacity(band.enabled ? 1 : 0.6)
                    }
                }
            }
        }
    }
}
