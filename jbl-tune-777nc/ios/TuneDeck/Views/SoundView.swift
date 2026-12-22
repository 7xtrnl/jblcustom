import SwiftUI

struct SoundView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: ProfileStore
    @EnvironmentObject private var bluetooth: BluetoothManager
    @State private var draft: SoundProfile?

    private var isDirty: Bool {
        guard let draft = draft, let current = store.activeProfile else { return false }
        return draft != current
    }

    var body: some View {
        Group {
            if let profile = Binding($draft) {
                editor(profile: profile)
            } else {
                ProgressView("Kein Profil geladen")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Klang & Gerät")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { syncDraft() }
        .onChange(of: store.editRevision) { _ in syncDraft() }
    }

    private func syncDraft() {
        draft = store.activeProfile
    }

    private func editor(profile: Binding<SoundProfile>) -> some View {
        let snapshot = bluetooth.snapshot
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard(profile: profile)
                eqCard(profile: profile, snapshot: snapshot)
                settingsCard(profile: profile, snapshot: snapshot)
                footerButtons()
            }
            .padding(16)
        }
    }

    // MARK: Kopf

    private func headerCard(profile: Binding<SoundProfile>) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(profile.wrappedValue.name)
                        .font(.headline)
                    Spacer(minLength: 8)
                    if profile.wrappedValue.builtin {
                        Pill(text: "EINGEBAUT")
                    }
                    if isDirty {
                        Pill(text: "GEÄNDERT", color: Theme.warn)
                    }
                }
                Text(profile.wrappedValue.description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Änderungen bleiben lokal, bis du speicherst. „Anwenden“ auf das Gerät ist gesperrt.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Equalizer

    private func eqCard(profile: Binding<SoundProfile>, snapshot: DeviceSnapshot?) -> some View {
        let deviceSlot = snapshot?.eq.customSlots.first
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Equalizer (PEQ, 10 Bänder)")

                HStack(spacing: 10) {
                    Text("Master")
                        .font(.subheadline)
                        .frame(width: 62, alignment: .leading)
                    Slider(value: profile.masterGainDb, in: -6...6, step: 0.5)
                        .tint(Theme.mint)
                    Text(Fmt.gain(profile.wrappedValue.masterGainDb))
                        .font(.caption.monospacedDigit())
                        .frame(width: 70, alignment: .trailing)
                }

                Divider().opacity(0.3)

                ForEach(profile.wrappedValue.eq.indices, id: \.self) { index in
                    BandRow(
                        band: Binding(
                            get: {
                                if profile.wrappedValue.eq.indices.contains(index) {
                                    return profile.wrappedValue.eq[index]
                                }
                                return EqBand(enabled: false, frequencyHz: 0, gainDb: 0, q: 1)
                            },
                            set: { newValue in
                                if profile.wrappedValue.eq.indices.contains(index) {
                                    profile.wrappedValue.eq[index] = newValue
                                }
                            }
                        ),
                        deviceBand: deviceBand(deviceSlot, index: index, profile: profile.wrappedValue)
                    )
                }

                FootnoteText("Frequenzen sind fest (32 Hz bis 16 kHz, wie gelesen). Q = 1,00 (gelesen), Bandbreite = Frequenz ÷ Q. Die Bandwerte des Geräts wurden nur gelesen; Schreibzugriffe sind nicht verifiziert.")
            }
        }
    }

    private func deviceBand(_ slot: CustomSlot?, index: Int, profile: SoundProfile) -> EqBandUi? {
        guard let slot = slot, slot.uiPresent, profile.eq.indices.contains(index) else { return nil }
        let hz = profile.eq[index].frequencyHz
        return slot.bands.first { abs($0.frequencyHz - hz) < 0.5 }
    }

    // MARK: Geräteeinstellungen

    private func settingsCard(profile: Binding<SoundProfile>, snapshot: DeviceSnapshot?) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Geräusche & Geräteeinstellungen")

                Picker("Geräuschmodus", selection: profile.settings.noiseMode) {
                    Text("ANC").tag("anc")
                    Text("Ambient Aware").tag("ambientAware")
                    Text("TalkThru").tag("talkThru")
                    Text("Aus").tag("off")
                }
                deviceCaption("Am Gerät: \(snapshot?.noise?.labelText ?? "nicht gelesen")")

                Divider().opacity(0.3)

                Toggle("Auto-Off", isOn: profile.settings.autoOffEnabled)
                    .tint(Theme.mint)
                Picker("Auto-Off-Zeit", selection: profile.settings.autoOffMinutes) {
                    Text("30 Minuten").tag(30)
                    Text("60 Minuten").tag(60)
                    Text("120 Minuten").tag(120)
                }
                .disabled(!profile.wrappedValue.settings.autoOffEnabled)
                deviceCaption(autoOffDeviceText(snapshot))

                Divider().opacity(0.3)

                Toggle("VoiceAware", isOn: profile.settings.voiceAwareEnabled)
                    .tint(Theme.mint)
                Picker("VoiceAware-Stufe", selection: profile.settings.voiceAwareLevel) {
                    Text("Niedrig").tag(1)
                    Text("Mittel").tag(2)
                    Text("Hoch").tag(3)
                }
                .disabled(!profile.wrappedValue.settings.voiceAwareEnabled)
                deviceCaption(voiceAwareDeviceText(snapshot))

                Divider().opacity(0.3)

                Toggle("Sprachansagen (An = gesprochen, Aus = Töne)", isOn: profile.settings.spokenPrompts)
                    .tint(Theme.mint)
                deviceCaption("Am Gerät: \(snapshot?.prompts?.label ?? "nicht gelesen")")

                Picker("Assistent", selection: profile.settings.assistant) {
                    Text("Telefon").tag("phone")
                    Text("Google Assistant").tag("google")
                }
                deviceCaption("Am Gerät: \(snapshot?.assistant?.label ?? "nicht gelesen")")

                Divider().opacity(0.3)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 10) {
                        Text("Balance")
                            .font(.subheadline)
                        Slider(value: balanceBinding(profile), in: 84...116, step: 1)
                            .tint(Theme.mint)
                        Text(Fmt.balance(profile.wrappedValue.settings.balanceLevel))
                            .font(.caption.monospacedDigit())
                            .frame(width: 88, alignment: .trailing)
                    }
                    Text("Stufe 84–116; 100 = Mitte, dann ist Balance aus.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                deviceCaption("Am Gerät: \(snapshot?.balance?.label ?? "nicht gelesen")")

                Toggle("SafeSound", isOn: profile.settings.safeSound)
                    .tint(Theme.mint)
                deviceCaption("Am Gerät: \(safeSoundDeviceText(snapshot))")

                Picker("Smart Audio & Video", selection: profile.settings.smartAvMode) {
                    Text("Normal").tag("normal")
                    Text("Audio").tag("audio")
                    Text("Video").tag("video")
                }
                deviceCaption(smartAvDeviceText(snapshot))

                FootnoteText("Diese Einstellungen sind aus der PairFree-Dokumentation bekannt, am Tune 777NC aber nicht als Schreibbefehl getestet. Speichern ändert nur das lokale Profil. Einen ANC-Stärkeregler gibt es hier nicht, weil er für dieses Modell nicht belegt ist.")
            }
        }
    }

    // MARK: Fußzeile

    private func footerButtons() -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    saveDraft()
                } label: {
                    Label("Profil speichern", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.mint.opacity(0.9))
                .foregroundStyle(Color.black)
                .disabled(!isDirty)

                Button {
                    draft = store.activeProfile
                    app.showBanner("Änderungen verworfen.")
                } label: {
                    Label("Verwerfen", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!isDirty)
            }

            Button {
                app.prepareApply()
            } label: {
                Label("Vorschau & Anwenden (gesperrt)", systemImage: "lock.shield")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.warn)
        }
    }

    private func saveDraft() {
        guard let draft = draft else { return }
        if let saved = store.update(draft) {
            self.draft = saved
            app.showBanner(store.lastMessage ?? "Profil gespeichert.")
        } else {
            app.showBanner(store.lastMessage ?? "Speichern fehlgeschlagen.")
        }
    }

    // MARK: Bindings und Gerätetexte

    private func balanceBinding(_ profile: Binding<SoundProfile>) -> Binding<Double> {
        Binding(
            get: { Double(profile.wrappedValue.settings.balanceLevel) },
            set: { profile.wrappedValue.settings.balanceLevel = Int($0.rounded()) }
        )
    }

    private func deviceCaption(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
    }

    private func autoOffDeviceText(_ snapshot: DeviceSnapshot?) -> String {
        guard let autoOff = snapshot?.autoOff else { return "Am Gerät: nicht gelesen" }
        return "Am Gerät: \(Fmt.onOff(autoOff.enabled)), \(autoOff.minutes) min"
    }

    private func voiceAwareDeviceText(_ snapshot: DeviceSnapshot?) -> String {
        guard let voiceAware = snapshot?.voiceAware else { return "Am Gerät: nicht gelesen" }
        return "Am Gerät: \(Fmt.onOff(voiceAware.enabled)), Stufe \(voiceAware.level)"
    }

    private func safeSoundDeviceText(_ snapshot: DeviceSnapshot?) -> String {
        guard let safe = snapshot?.safeSound else { return "nicht gelesen" }
        return Fmt.onOff(safe)
    }

    private func smartAvDeviceText(_ snapshot: DeviceSnapshot?) -> String {
        guard let smart = snapshot?.smartAv else { return "Am Gerät: nicht gelesen" }
        return "Am Gerät: \(smart.profileLabel) [\(smart.aac), \(smart.sbc), \(smart.latency1), \(smart.latency2)]"
    }
}

private struct BandRow: View {
    @Binding var band: EqBand
    let deviceBand: EqBandUi?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Toggle("", isOn: $band.enabled)
                    .labelsHidden()
                    .tint(Theme.mint)
                Text(Fmt.freq(band.frequencyHz))
                    .font(.subheadline.weight(.medium))
                    .frame(width: 60, alignment: .leading)
                Slider(value: $band.gainDb, in: -6...6, step: 0.5)
                    .tint(Theme.mint)
                    .disabled(!band.enabled)
                Text(Fmt.gain(band.gainDb))
                    .font(.caption.monospacedDigit())
                    .frame(width: 68, alignment: .trailing)
            }
            if let deviceBand = deviceBand {
                Text("Gerät (gelesen): \(Fmt.gain(deviceBand.gainDb)) · \(deviceBand.enabled ? "an" : "aus")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 44)
            }
        }
        .opacity(band.enabled ? 1 : 0.55)
    }
}
