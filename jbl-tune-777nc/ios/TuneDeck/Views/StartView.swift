import SwiftUI

struct StartView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: ProfileStore
    @EnvironmentObject private var bluetooth: BluetoothManager
    @Binding var tab: AppTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                statusCard
                quickActions
                if let profile = store.activeProfile {
                    activeProfileCard(profile)
                }
                if let snapshot = bluetooth.snapshot {
                    snapshotCard(snapshot)
                }
                FootnoteText("Alle Funktionen laufen lokal auf dem iPhone. TuneDeck sendet nur die 30 dokumentierten Leseanfragen. Schreibzugriffe auf das Gerät sind gesperrt, weil sie am JBL Tune 777NC nicht verifiziert sind.")
            }
            .padding(16)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("TuneDeck")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Hero

    private var hero: some View {
        Image("HeroStudio")
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .clipped()
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [Color.clear, Theme.background.opacity(0.92)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 130)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TuneDeck")
                        .font(.title.bold())
                    Text("JBL Tune 777NC · Firmware 1.5.0 · lokal")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
    }

    // MARK: Status

    private var statusCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Status")
                InfoRow(label: "Gerät", value: bluetooth.linkState.text)
                InfoRow(label: "Gerätestand", value: snapshotValue)
                InfoRow(label: "Aktives Profil", value: store.activeProfile?.name ?? "–")
                HStack {
                    Text("Schreiben")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Pill(text: "GESPERRT · nicht verifiziert", color: Theme.warn)
                }
            }
        }
    }

    private var snapshotValue: String {
        guard let snapshot = bluetooth.snapshot else {
            return "Kein Snapshot geladen"
        }
        let firmware = snapshot.firmware.map { "FW \($0)" } ?? "FW unbekannt"
        return "\(Fmt.source(snapshot.source)) · \(firmware)"
    }

    // MARK: Schnellaktionen

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Schnellaktionen")
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                actionButton("Gerät verbinden", "dot.radiowaves.left.and.right", Theme.mint) {
                    tab = .device
                }
                actionButton("EQ & Gerät", "slider.horizontal.3", Theme.mint) {
                    tab = .sound
                }
                actionButton("Profile", "square.stack.3d.up", Theme.mint) {
                    tab = .profiles
                }
                actionButton("Vorschau & Anwenden", "lock.shield", Theme.warn) {
                    app.prepareApply()
                }
                actionButton("Rückgängig", "arrow.uturn.backward", store.canUndo ? Theme.mint : Theme.muted, disabled: !store.canUndo) {
                    app.undo()
                }
                actionButton("Beispiel-Snapshot", "tray.and.arrow.down", Theme.mint) {
                    app.loadSampleSnapshot()
                }
            }
        }
    }

    private func actionButton(
        _ title: String,
        _ icon: String,
        _ tint: Color,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.title3)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(tint.opacity(0.35), lineWidth: 1)
            )
            .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    // MARK: Aktives Profil

    private func activeProfileCard(_ profile: SoundProfile) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionHeader(title: "Aktives Profil")
                    Spacer()
                    Button("Bearbeiten") { tab = .sound }
                        .font(.caption.weight(.semibold))
                }
                Text(profile.name)
                    .font(.headline)
                Text(profile.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                InfoRow(label: "EQ", value: Fmt.eqGainsSummary(profile.eq))
                InfoRow(label: "Master", value: Fmt.gain(profile.masterGainDb))
                InfoRow(label: "Geräuschmodus", value: Fmt.noise(profile.settings.noiseMode))
                InfoRow(label: "Auto-Off", value: "\(Fmt.onOff(profile.settings.autoOffEnabled)), \(profile.settings.autoOffMinutes) min")
                InfoRow(label: "VoiceAware", value: profile.settings.voiceAwareEnabled ? Fmt.vaLevel(profile.settings.voiceAwareLevel) : "Aus")
                InfoRow(label: "Assistent", value: Fmt.assistant(profile.settings.assistant))
                InfoRow(label: "Balance", value: Fmt.balance(profile.settings.balanceLevel))
                InfoRow(label: "SafeSound", value: Fmt.onOff(profile.settings.safeSound))
                InfoRow(label: "Smart A/V", value: Fmt.smartAv(profile.settings.smartAvMode))
            }
        }
    }

    // MARK: Gerätestand

    private func snapshotCard(_ snapshot: DeviceSnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionHeader(title: "Gerätestand")
                    Spacer()
                    Button("Details") { tab = .device }
                        .font(.caption.weight(.semibold))
                }
                InfoRow(label: "Geräuschmodus", value: snapshot.noise?.labelText ?? "nicht gelesen")
                InfoRow(label: "Auto-Off", value: snapshot.autoOff.map { "\(Fmt.onOff($0.enabled)), \($0.minutes) min" } ?? "nicht gelesen")
                InfoRow(label: "Batterie", value: snapshot.batteryPercent.map { "\($0) %" } ?? "nicht gelesen")
                if let slot = snapshot.eq.customSlots.first {
                    InfoRow(label: "EQ-Slot 0", value: slot.uiPresent ? "\(Fmt.eqGainsSummary(slot.bands)) dB" : "nicht gelesen")
                    InfoRow(label: "EQ-Peak", value: slot.peakDb.map { Fmt.db2($0) } ?? "leer")
                }
                if let firstWarning = snapshot.warnings.first {
                    FootnoteText(firstWarning + (snapshot.warnings.count > 1 ? " (weitere Hinweise im Tab „Gerät“)" : ""))
                }
            }
        }
    }
}
