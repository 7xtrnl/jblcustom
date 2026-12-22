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
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .foregroundStyle(Theme.mint)
                                Text("Noch kein Gerätestand")
                                    .font(.subheadline.weight(.semibold))
                            }
                            Text("Verbinde dich mit dem Tune 777NC (Leseprobe) oder lade den Beispiel-Snapshot der Leseprobe vom 21.12.2026.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                logCard
                FootnoteText("Nur Leseanfragen (30): Identität, Status, Einstellungen und EQ-Befund. Keine Schreibzugriffe, keine NV-Schreibbefehle, kein Firmware-Flash, kein Reset.")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(StudioBackground())
        .navigationTitle("Gerät & Diagnose")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Verbindung

    private var connectionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    SectionHeader(title: "Verbindung")
                    Spacer()
                    Pill(text: linkStatePill, color: linkStateColor)
                }

                HStack(spacing: 10) {
                    StatusDot(color: linkStateColor)
                    Text(bluetooth.linkState.text)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(bluetooth.statusMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if case .reading(let label, let progress) = bluetooth.linkState {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: progress)
                            .tint(Theme.mint)
                        HStack {
                            Text("Leseanfrage: \(label)")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                            Spacer()
                            Text("\(Int(progress * 100)) %")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.mint)
                        }
                    }
                    .padding(10)
                    .background(Theme.mint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if let failure = bluetooth.linkState.failureMessage {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.octagon.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.danger)
                        Text(failure)
                            .font(.caption)
                            .foregroundStyle(Theme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.danger.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Theme.danger.opacity(0.35), lineWidth: 1)
                    )
                }

                if !bluetooth.isScanning && !bluetooth.linkState.isConnectedOrBusy {
                    Button {
                        bluetooth.startScan()
                    } label: {
                        Label("Scan starten", systemImage: "magnifyingglass")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }

                if bluetooth.isScanning {
                    Button {
                        bluetooth.stopScan()
                    } label: {
                        Label("Scan stoppen", systemImage: "stop.circle")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                if bluetooth.linkState.isReady {
                    Button {
                        bluetooth.restartReadPlan()
                    } label: {
                        Label("Leseprobe erneut starten", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                if bluetooth.linkState.isConnectedOrBusy {
                    Button {
                        bluetooth.disconnect()
                    } label: {
                        Label("Trennen", systemImage: "xmark.circle")
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.danger))
                }

                Button {
                    app.loadSampleSnapshot()
                } label: {
                    Label("Beispiel-Snapshot laden", systemImage: "tray.and.arrow.down")
                }
                .buttonStyle(SecondaryButtonStyle())

                FootnoteText("CoreBluetooth zeigt unter iOS keine BLE-Adresse, sondern eine UUID. Der Scan filtert auf Namen mit „777“, „JBL“ oder „Tune“. Der RACE-Dienst muss vom Gerät angeboten werden; das ist auf dem iPhone noch nicht getestet. Pairing oder Notify kann einen iOS-Systemdialog auslösen.")
            }
        }
    }

    private var linkStateColor: Color {
        switch bluetooth.linkState {
        case .ready, .reading:
            return Theme.mint
        case .connecting, .discovering, .scanning:
            return Theme.warn
        case .failed:
            return Theme.danger
        case .idle:
            return Theme.muted
        }
    }

    private var linkStatePill: String {
        switch bluetooth.linkState {
        case .ready: return "BEREIT"
        case .reading: return "LIEST"
        case .scanning, .connecting, .discovering: return "AKTIV"
        case .failed: return "FEHLER"
        case .idle: return "OFFLINE"
        }
    }

    private var devicesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Gefundene Geräte")
                if bluetooth.devices.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Suche läuft … Gerät in der Nähe einschalten und ggf. kurz verbinden.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                ForEach(bluetooth.devices) { device in
                    HStack(spacing: 10) {
                        Image(systemName: "headphones")
                            .foregroundStyle(Theme.mint)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.subheadline.weight(.medium))
                            Text("RSSI \(device.rssi) dBm · \(device.id.uuidString.prefix(8))…")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 8)
                        Button("Verbinden") {
                            bluetooth.connect(device)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Theme.mint.opacity(0.14), in: Capsule())
                        .overlay(Capsule().stroke(Theme.mint.opacity(0.4), lineWidth: 0.5))
                        .frame(minHeight: 44)
                        .accessibilityLabel("Mit \(device.name) verbinden")
                    }
                }
            }
        }
    }

    // MARK: Snapshot-Karten

    private func identityCard(_ s: DeviceSnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(title: "Identität & Status")
                    Spacer()
                    Pill(text: sourcePill(s.source), color: s.source == "live" ? Theme.mint : Theme.muted)
                }
                InfoRow(label: "Chip", value: s.chip ?? "nicht gelesen")
                InfoRow(label: "SDK-Familie", value: s.chipFamily ?? "unbekannt")
                InfoRow(label: "NVDM-Version", value: s.nvdmVersion.map { String($0) } ?? "nicht gelesen")
                InfoRow(label: "Modellpräfix", value: s.modelPrefix ?? "nicht gelesen")
                InfoRow(label: "Modellfeld", value: s.modelNameField ?? "nicht gelesen")
                InfoRow(label: "Firmware", value: s.firmware ?? "nicht gelesen")
                InfoRow(label: "Batterie", value: batteryText(s))
                if !s.capturedAt.isEmpty {
                    InfoRow(label: "Erfasst", value: s.capturedAt)
                }
            }
        }
    }

    private func sourcePill(_ source: String) -> String {
        switch source {
        case "sample": return "BEISPIEL"
        case "live": return "LIVE"
        case "evidence": return "EVIDENZ"
        default: return source.uppercased()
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
            VStack(alignment: .leading, spacing: 10) {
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
                VStack(alignment: .leading, spacing: 10) {
                    InfoRow(label: "Audiopfad", value: eqPathText(s))
                    InfoRow(label: "Subset-Schlüssel", value: s.eq.subsetKey ?? "nicht gelesen")
                    InfoRow(label: "Laufende Gruppe", value: runningText(s))
                    if s.eq.groups.isEmpty {
                        Text("Keine Subset-Gruppen gelesen.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    } else {
                        Divider().overlay(Theme.cardStroke)
                        ForEach(s.eq.groups) { group in
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Gruppe \(group.index): \(group.recordKey) · \(groupKindText(group))")
                                    .font(.caption.weight(.semibold))
                                Text("Einträge: " + group.entries.map { "\($0.key) (Art \($0.kind))" }.joined(separator: ", "))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(Theme.muted)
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
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Hinweise zur Einordnung")
            ForEach(warnings.indices, id: \.self) { index in
                let warning = warnings[index]
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.warn)
                    Text(warning)
                        .font(.caption)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.warn.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Theme.warn.opacity(0.25), lineWidth: 1)
                )
            }
        }
    }

    private func missingCard(_ missing: [String]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: "Nicht beantwortet (\(missing.count))")
                Text(missing.joined(separator: ", "))
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    // MARK: Protokoll

    private var logCard: some View {
        Card {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 4) {
                    if bluetooth.log.isEmpty {
                        Text("Noch keine Einträge.")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    ForEach(bluetooth.log.indices.reversed(), id: \.self) { index in
                        Text(bluetooth.log[index])
                            .font(.caption2.monospaced())
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 8)
            } label: {
                HStack {
                    SectionHeader(title: "Protokoll")
                    Spacer()
                    Text("\(bluetooth.log.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            .tint(Theme.mint)
        }
    }
}

private struct SlotCard: View {
    let slot: CustomSlot

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("Slot \(slot.slot)")
                        .font(.subheadline.weight(.semibold))
                    if slot.active {
                        Pill(text: "AKTIV")
                    }
                    if slot.listedInSubset {
                        Pill(text: "IM SUBSET", color: Theme.mint)
                    } else {
                        Pill(text: "NICHT IM SUBSET", color: Theme.warn)
                    }
                    Spacer(minLength: 0)
                }
                InfoRow(label: "Kategorie", value: slot.extra?.categoryLabel ?? slot.categoryLabel)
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
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    Divider().overlay(Theme.cardStroke)
                    ForEach(slot.bands) { band in
                        HStack(spacing: 6) {
                            Text(Fmt.freq(band.frequencyHz))
                                .frame(width: 62, alignment: .leading)
                            Text(band.enabled ? "an" : "aus")
                                .foregroundStyle(band.enabled ? Theme.mint : Theme.muted)
                                .frame(width: 32, alignment: .leading)
                            Text(Fmt.gain(band.gainDb))
                                .frame(width: 70, alignment: .trailing)
                            Text("Q \(Fmt.q(band.q))")
                                .foregroundStyle(Theme.secondaryText)
                                .frame(width: 64, alignment: .trailing)
                        }
                        .font(.caption.monospacedDigit())
                        .opacity(band.enabled ? 1 : 0.6)
                    }
                }
            }
        }
    }
}
