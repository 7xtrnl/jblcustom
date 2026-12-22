import SwiftUI
import UniformTypeIdentifiers

struct ProfilesView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: ProfileStore
    @EnvironmentObject private var bluetooth: BluetoothManager

    @State private var renameTarget: SoundProfile?
    @State private var renameText = ""
    @State private var deleteTarget: SoundProfile?
    @State private var showingImporter = false
    @State private var exportURL: URL?
    @State private var compareA = ""
    @State private var compareB = ""
    @State private var comparison: [ProfileDifference] = []
    @State private var showingCompare = false

    var body: some View {
        List {
            Section {
                ForEach(store.profiles) { profile in
                    ProfileRow(
                        profile: profile,
                        isActive: profile.id == store.activeProfile?.id,
                        onSelect: {
                            store.select(profile.id)
                            app.showBanner(store.lastMessage ?? "Profil gewählt.")
                        },
                        onRename: {
                            renameText = profile.name
                            renameTarget = profile
                        },
                        onDuplicate: {
                            store.duplicate(profile)
                            app.showBanner(store.lastMessage ?? "Profil kopiert.")
                        },
                        onDelete: { deleteTarget = profile }
                    )
                }
            } header: {
                Text("Profile (\(store.profiles.count))")
            } footer: {
                Text("Eingebaute Profile sind Beispiele. Eigene Profile bleiben lokal auf dem iPhone. „Rückgängig“ oben links nimmt die letzte Änderung zurück.")
            }

            Section("Vergleichen") {
                Picker("Profil A", selection: $compareA) {
                    ForEach(store.profiles) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                Picker("Profil B", selection: $compareB) {
                    ForEach(store.profiles) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                Button {
                    runCompare()
                } label: {
                    Label("Profile vergleichen", systemImage: "arrow.left.arrow.right")
                }
            }

            Section {
                Button {
                    exportBundle()
                } label: {
                    Label("Bundle exportieren (JSON)", systemImage: "square.and.arrow.up.on.square")
                }
                if let url = exportURL {
                    ShareLink(item: url) {
                        Label("Export teilen oder sichern", systemImage: "square.and.arrow.up")
                    }
                }
                Button {
                    showingImporter = true
                } label: {
                    Label("Bundle importieren (JSON)", systemImage: "square.and.arrow.down.on.square")
                }
            } header: {
                Text("Import & Export")
            } footer: {
                Text("Das Bundle enthält alle Profile, das aktive Profil und – falls geladen – den Gerätestand als JSON. Beim Import werden Profile angehängt; doppelte IDs werden neu vergeben. Der Gerätestand aus einem Bundle wird ignoriert.")
            }

            if !store.lastWarnings.isEmpty {
                Section("Hinweise") {
                    ForEach(Array(store.lastWarnings.enumerated()), id: \.offset) { _, warning in
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    app.undo()
                } label: {
                    Label("Rückgängig", systemImage: "arrow.uturn.backward")
                }
                .disabled(!store.canUndo)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    store.addNew()
                    app.showBanner(store.lastMessage ?? "Neues Profil angelegt.")
                } label: {
                    Label("Neues Profil", systemImage: "plus")
                }
            }
        }
        .onAppear {
            if store.profile(withID: compareA)?.id != compareA || compareA.isEmpty {
                compareA = store.profiles.first?.id ?? ""
            }
            if store.profile(withID: compareB)?.id != compareB || compareB.isEmpty {
                compareB = store.profiles.dropFirst().first?.id ?? store.profiles.first?.id ?? ""
            }
        }
        .alert("Profil umbenennen", isPresented: renameAlertBinding) {
            TextField("Name", text: $renameText)
            Button("Speichern") { commitRename() }
            Button("Abbrechen", role: .cancel) { renameTarget = nil }
        } message: {
            Text("Neuer Name für das Profil.")
        }
        .confirmationDialog(
            "Profil löschen?",
            isPresented: deleteDialogBinding,
            titleVisibility: .visible
        ) {
            Button("„\(deleteTarget?.name ?? "")“ löschen", role: .destructive) {
                if let target = deleteTarget {
                    store.delete(target)
                    app.showBanner(store.lastMessage ?? "Profil gelöscht.")
                }
                deleteTarget = nil
            }
            Button("Abbrechen", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Die Löschung lässt sich mit „Rückgängig“ zurücknehmen.")
        }
        .sheet(isPresented: $showingCompare) {
            compareSheet
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [UTType.json],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
    }

    // MARK: Bindings für Dialoge

    private var renameAlertBinding: Binding<Bool> {
        Binding(
            get: { renameTarget != nil },
            set: { newValue in
                if !newValue { renameTarget = nil }
            }
        )
    }

    private var deleteDialogBinding: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { newValue in
                if !newValue { deleteTarget = nil }
            }
        )
    }

    // MARK: Aktionen

    private func commitRename() {
        guard var target = renameTarget else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            app.showBanner("Der Name darf nicht leer sein.")
            return
        }
        target.name = trimmed
        if store.update(target) != nil {
            app.showBanner(store.lastMessage ?? "Profil umbenannt.")
        } else {
            app.showBanner(store.lastMessage ?? "Umbenennen fehlgeschlagen.")
        }
        renameTarget = nil
    }

    private func runCompare() {
        guard let a = store.profiles.first(where: { $0.id == compareA }),
              let b = store.profiles.first(where: { $0.id == compareB }) else {
            app.showBanner("Bitte zwei Profile auswählen.")
            return
        }
        do {
            comparison = try store.compare(a, b)
            showingCompare = true
        } catch {
            app.showBanner(error.localizedDescription)
        }
    }

    private func exportBundle() {
        do {
            let json = try store.exportJSON(snapshot: bluetooth.snapshot)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("TuneDeck-Profile.json")
            try Data(json.utf8).write(to: url, options: .atomic)
            exportURL = url
            app.showBanner("Bundle erstellt (\(store.profiles.count) Profile). Über „Teilen“ sichern oder weitergeben.")
        } catch {
            app.showBanner("Export fehlgeschlagen: \(error.localizedDescription)")
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            app.showBanner("Import abgebrochen: \(error.localizedDescription)")
        case .success(let urls):
            guard let url = urls.first else {
                app.showBanner("Keine Datei ausgewählt.")
                return
            }
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let data = try Data(contentsOf: url)
                guard let text = String(data: data, encoding: .utf8) else {
                    app.showBanner("Die Datei ist kein UTF-8-Text.")
                    return
                }
                let warnings = try store.importJSON(text)
                let base = store.lastMessage ?? "Profile importiert."
                if warnings.isEmpty {
                    app.showBanner(base)
                } else {
                    app.showBanner("\(base) Hinweise: \(warnings.joined(separator: " "))")
                }
            } catch {
                app.showBanner("Import fehlgeschlagen: \(error.localizedDescription)")
            }
        }
    }

    // MARK: Vergleichsblatt

    private var compareSheet: some View {
        NavigationStack {
            List {
                if comparison.isEmpty {
                    Text("Keine Unterschiede zwischen den gewählten Profilen.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(comparison) { difference in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(difference.label)
                                .font(.subheadline.weight(.semibold))
                            HStack(alignment: .top, spacing: 8) {
                                Text("A")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Theme.mint)
                                Text(difference.a)
                                    .font(.caption)
                            }
                            HStack(alignment: .top, spacing: 8) {
                                Text("B")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(Theme.warn)
                                Text(difference.b)
                                    .font(.caption)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Vergleich")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { showingCompare = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct ProfileRow: View {
    let profile: SoundProfile
    let isActive: Bool
    let onSelect: () -> Void
    let onRename: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(profile.name)
                    .font(.headline)
                if isActive {
                    Pill(text: "AKTIV")
                }
                if profile.builtin {
                    Pill(text: "EINGEBAUT", color: Theme.muted)
                }
                Spacer(minLength: 0)
            }
            Text(profile.description)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("EQ \(Fmt.eqGainsSummary(profile.eq)) dB · Master \(Fmt.gain(profile.masterGainDb))")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(settingsLine)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if !isActive {
                        Button("Aktiv setzen", action: onSelect)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    Button("Umbenennen", action: onRename)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Kopieren", action: onDuplicate)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    if !profile.builtin {
                        Button("Löschen", role: .destructive, action: onDelete)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.white.opacity(0.05))
    }

    private var settingsLine: String {
        let s = profile.settings
        let va = s.voiceAwareEnabled ? Fmt.vaLevel(s.voiceAwareLevel) : "Aus"
        return "\(Fmt.noise(s.noiseMode)) · Auto-Off \(s.autoOffEnabled ? "\(s.autoOffMinutes) min" : "Aus") · VoiceAware \(va) · Balance \(Fmt.balance(s.balanceLevel)) · \(Fmt.smartAv(s.smartAvMode))"
    }
}
