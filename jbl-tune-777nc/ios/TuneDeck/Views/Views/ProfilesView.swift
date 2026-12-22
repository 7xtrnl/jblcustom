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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                profilesSection
                compareSection
                transferSection
                if !store.lastWarnings.isEmpty {
                    warningsSection
                }
                FootnoteText("Eingebaute Profile sind Beispiele. Eigene Profile bleiben lokal auf dem iPhone. „Rückgängig“ oben links nimmt die letzte Änderung zurück.")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(StudioBackground())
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

    // MARK: Profile

    private var profilesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Profile", trailing: "\(store.profiles.count)")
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
        }
    }

    // MARK: Vergleichen

    private var compareSection: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Vergleichen")
                HStack(spacing: 10) {
                    profilePicker("A", selection: $compareA)
                    profilePicker("B", selection: $compareB)
                }
                Button {
                    runCompare()
                } label: {
                    Label("Profile vergleichen", systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func profilePicker(_ tag: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Profil \(tag)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryText)
            Picker("Profil \(tag)", selection: selection) {
                ForEach(store.profiles) { profile in
                    Text(profile.name).tag(profile.id)
                }
            }
            .pickerStyle(.menu)
            .tint(Theme.mint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Import & Export

    private var transferSection: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Import & Export")
                Button {
                    exportBundle()
                } label: {
                    Label("Bundle exportieren (JSON)", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(SecondaryButtonStyle())

                if let url = exportURL {
                    ShareLink(item: url) {
                        Label("Export teilen oder sichern", systemImage: "square.and.arrow.up.on.square")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Button {
                    showingImporter = true
                } label: {
                    Label("Bundle importieren (JSON)", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(SecondaryButtonStyle())

                FootnoteText("Das Bundle enthält alle Profile, das aktive Profil und – falls geladen – den Gerätestand als JSON. Beim Import werden Profile angehängt; doppelte IDs werden neu vergeben. Der Gerätestand aus einem Bundle wird ignoriert.")
            }
        }
    }

    // MARK: Hinweise

    private var warningsSection: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Hinweise")
                ForEach(store.lastWarnings.indices, id: \.self) { index in
                    let warning = store.lastWarnings[index]
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(Theme.warn)
                        Text(warning)
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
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
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if comparison.isEmpty {
                        Card {
                            Text("Keine Unterschiede zwischen den gewählten Profilen.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    } else {
                        ForEach(comparison) { difference in
                            Card {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(difference.label)
                                        .font(.subheadline.weight(.semibold))
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("A")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Theme.mint)
                                            .frame(width: 16, alignment: .leading)
                                        Text(difference.a)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    HStack(alignment: .top, spacing: 8) {
                                        Text("B")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Theme.warn)
                                            .frame(width: 16, alignment: .leading)
                                        Text(difference.b)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(StudioBackground())
            .navigationTitle("Vergleich")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { showingCompare = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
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
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(profile.name)
                        .font(.headline)
                    if isActive {
                        Pill(text: "AKTIV")
                    }
                    if profile.builtin {
                        Pill(text: "EINGEBAUT", color: Theme.muted)
                    }
                }
                Text(profile.description)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                EqMiniBars(bands: profile.eq)

                InfoRow(label: "EQ", value: Fmt.eqGainsSummary(profile.eq))
                InfoRow(label: "Master", value: Fmt.gain(profile.masterGainDb))
                Text(settingsLine)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    if !isActive {
                        miniButton("Aktiv setzen", tint: Theme.mint, action: onSelect)
                    }
                    miniButton("Umbenennen", tint: Theme.muted, action: onRename)
                    miniButton("Kopieren", tint: Theme.muted, action: onDuplicate)
                    if !profile.builtin {
                        miniButton("Löschen", tint: Theme.danger, action: onDelete)
                    }
                }
            }
        }
    }

    private func miniButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.3), lineWidth: 0.5))
            .frame(minHeight: 44)
    }

    private var settingsLine: String {
        let s = profile.settings
        let va = s.voiceAwareEnabled ? Fmt.vaLevel(s.voiceAwareLevel) : "Aus"
        return "\(Fmt.noise(s.noiseMode)) · Auto-Off \(s.autoOffEnabled ? "\(s.autoOffMinutes) min" : "Aus") · VoiceAware \(va) · Balance \(Fmt.balance(s.balanceLevel)) · \(Fmt.smartAv(s.smartAvMode))"
    }
}
