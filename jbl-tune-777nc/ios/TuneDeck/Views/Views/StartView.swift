import SwiftUI

struct StartView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: ProfileStore
    @EnvironmentObject private var bluetooth: BluetoothManager
    @Binding var tab: AppTab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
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
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(StudioBackground())
        .navigationTitle("TuneDeck")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Hero

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Image("HeroStudio")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 210)
                .clipped()

            LinearGradient(
                colors: [Color.clear, Theme.backgroundBottom.opacity(0.95)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 150)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Image("AppMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text("TuneDeck")
                        .font(.title.bold())
                }
                Text("JBL Tune 777NC · Firmware 1.5.0 · lokal")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                .stroke(Theme.cardStroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
    }

    // MARK: Status

    private var statusCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Status")

                HStack(spacing: 10) {
                    StatusDot(color: linkColor)
                    Text(bluetooth.linkState.text)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(Theme.cardStroke)

                InfoRow(label: "Gerätestand", value: snapshotValue)
                InfoRow(label: "Aktives Profil", value: store.activeProfile?.name ?? "–")

                HStack {
                    Label("Schreiben", systemImage: "lock.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                    Pill(text: "GESPERRT · nicht verifiziert", color: Theme.warn)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var linkColor: Color {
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
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(disabled ? Theme.muted : .primary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(tint.opacity(disabled ? 0.12 : 0.30), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(title)
    }

    // MARK: Aktives Profil

    private func activeProfileCard(_ profile: SoundProfile) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(title: "Aktives Profil")
                    Spacer()
                    Button("Bearbeiten") { tab = .sound }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                }
                Text(profile.name)
                    .font(.headline)
                Text(profile.description)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                EqMiniBars(bands: profile.eq)

                Divider().overlay(Theme.cardStroke)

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
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(title: "Gerätestand")
                    Spacer()
                    Button("Details") { tab = .device }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                }
                InfoRow(label: "Geräuschmodus", value: snapshot.noise?.labelText ?? "nicht gelesen")
                InfoRow(label: "Auto-Off", value: snapshot.autoOff.map { "\(Fmt.onOff($0.enabled)), \($0.minutes) min" } ?? "nicht gelesen")
                InfoRow(label: "Batterie", value: snapshot.batteryPercent.map { "\($0) %" } ?? "nicht gelesen")
                if let slot = snapshot.eq.customSlots.first {
                    InfoRow(label: "EQ-Slot 0", value: slot.uiPresent ? "\(Fmt.eqGainsSummary(slot.bands)) dB" : "nicht gelesen")
                    InfoRow(label: "EQ-Peak", value: slot.peakDb.map { Fmt.db2($0) } ?? "leer")
                }
                if let firstWarning = snapshot.warnings.first {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(Theme.warn)
                        FootnoteText(firstWarning + (snapshot.warnings.count > 1 ? " (weitere Hinweise im Tab „Gerät“)" : ""))
                    }
                }
            }
        }
    }
}
