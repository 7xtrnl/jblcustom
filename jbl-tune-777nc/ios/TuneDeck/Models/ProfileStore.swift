import Foundation
import Combine

/// Lokaler Speicher für Profile (Application Support/TuneDeck/profiles.json).
/// Alle Änderungen laufen durch die Normalisierung des Rust-Kerns und lassen
/// sich mit einem Schritt rückgängig machen.
@MainActor
final class ProfileStore: ObservableObject {
    @Published private(set) var profiles: [SoundProfile] = []
    @Published private(set) var activeProfileID: String?
    @Published private(set) var canUndo = false
    @Published private(set) var editRevision = 0
    @Published var lastMessage: String?
    @Published var lastWarnings: [String] = []

    private let core = CoreBridge.shared
    private var undoStack: [(profiles: [SoundProfile], activeID: String?)] = []

    private struct Stored: Codable {
        var schemaVersion: Int
        var activeProfileId: String?
        var profiles: [SoundProfile]
    }

    private var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = base.appendingPathComponent("TuneDeck", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("profiles.json")
    }

    init() {
        load()
    }

    var activeProfile: SoundProfile? {
        if let id = activeProfileID, let match = profiles.first(where: { $0.id == id }) {
            return match
        }
        return profiles.first
    }

    func profile(withID id: String) -> SoundProfile? {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return profiles.first { $0.id.caseInsensitiveCompare(key) == .orderedSame } ?? profiles.first
    }

    // MARK: Persistenz

    private func load() {
        if let data = try? Data(contentsOf: fileURL),
           let stored = try? JSONDecoder().decode(Stored.self, from: data),
           stored.schemaVersion == 1,
           !stored.profiles.isEmpty {
            profiles = stored.profiles
            if let id = stored.activeProfileId, stored.profiles.contains(where: { $0.id == id }) {
                activeProfileID = id
            } else {
                activeProfileID = stored.profiles.first?.id
            }
        } else {
            profiles = core.sampleProfiles()
            activeProfileID = profiles.first?.id
            save()
        }
        undoStack = []
        canUndo = false
    }

    private func save() {
        let stored = Stored(schemaVersion: 1, activeProfileId: activeProfileID, profiles: profiles)
        guard let data = try? JSONEncoder().encode(stored) else { return }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            lastMessage = "Speichern fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    private func pushUndo() {
        undoStack.append((profiles: profiles, activeID: activeProfileID))
        if undoStack.count > 20 {
            undoStack.removeFirst()
        }
        canUndo = true
    }

    private func bumpRevision() {
        editRevision &+= 1
    }

    // MARK: Aktionen

    func select(_ id: String) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeProfileID = id
        lastMessage = "Aktives Profil: \(profiles.first(where: { $0.id == id })?.name ?? id)"
        save()
        bumpRevision()
    }

    /// Normalisiert und speichert ein Profil. Liefert das gespeicherte Profil zurück.
    @discardableResult
    func update(_ profile: SoundProfile) -> SoundProfile? {
        do {
            let (normalized, changes) = try core.normalize(profile)
            pushUndo()
            if let index = profiles.firstIndex(where: { $0.id == normalized.id }) {
                profiles[index] = normalized
            } else {
                profiles.append(normalized)
            }
            activeProfileID = normalized.id
            lastMessage = changes.isEmpty
                ? "Profil „\(normalized.name)“ gespeichert."
                : "Profil „\(normalized.name)“ gespeichert; \(changes.count) Wert(e) angepasst."
            lastWarnings = changes.map { $0.message }
            save()
            bumpRevision()
            return normalized
        } catch {
            lastMessage = error.localizedDescription
            return nil
        }
    }

    func addNew() {
        let base = activeProfile
        let newProfile = SoundProfile(
            schemaVersion: base?.schemaVersion ?? 1,
            id: UUID().uuidString.lowercased(),
            name: "Neues Profil",
            description: "Eigenes Profil.",
            builtin: false,
            eq: base?.eq ?? [],
            masterGainDb: base?.masterGainDb ?? 0,
            settings: base?.settings ?? DeviceSettings(
                noiseMode: "anc",
                autoOffEnabled: true,
                autoOffMinutes: 60,
                voiceAwareEnabled: false,
                voiceAwareLevel: 2,
                spokenPrompts: true,
                assistant: "phone",
                balanceLevel: 100,
                safeSound: false,
                smartAvMode: "normal"
            )
        )
        guard let saved = update(newProfile) else { return }
        activeProfileID = saved.id
        save()
        bumpRevision()
        lastMessage = "Neues Profil angelegt. Name und Werte können jetzt bearbeitet werden."
    }

    func duplicate(_ profile: SoundProfile) {
        var copy = profile
        copy.id = UUID().uuidString.lowercased()
        copy.name = "\(profile.name) Kopie"
        copy.builtin = false
        guard let saved = update(copy) else { return }
        activeProfileID = saved.id
        save()
        bumpRevision()
        lastMessage = "Profil kopiert: „\(saved.name)“."
    }

    func delete(_ profile: SoundProfile) {
        guard !profile.builtin else {
            lastMessage = "Eingebaute Profile können nicht gelöscht werden."
            return
        }
        pushUndo()
        profiles.removeAll { $0.id == profile.id }
        if activeProfileID == profile.id {
            activeProfileID = profiles.first?.id
        }
        lastMessage = "Profil „\(profile.name)“ gelöscht. Rückgängig möglich."
        save()
        bumpRevision()
    }

    @discardableResult
    func undo() -> Bool {
        guard let previous = undoStack.popLast() else {
            lastMessage = "Nichts zum Rückgängigmachen."
            return false
        }
        profiles = previous.profiles
        activeProfileID = previous.activeID
        canUndo = !undoStack.isEmpty
        lastMessage = "Änderung rückgängig gemacht."
        lastWarnings = []
        save()
        bumpRevision()
        return true
    }

    func compare(_ a: SoundProfile, _ b: SoundProfile) throws -> [ProfileDifference] {
        try core.compareProfiles(a, b)
    }

    // MARK: Import / Export

    func exportJSON(snapshot: DeviceSnapshot? = nil) throws -> String {
        let bundle = try core.exportBundle(
            profiles: profiles,
            activeProfileId: activeProfileID,
            snapshot: snapshot
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(bundle)
        guard let text = String(data: data, encoding: .utf8) else {
            throw CoreError.message("Bundle konnte nicht als Text geschrieben werden.")
        }
        return text
    }

    /// Importiert ein Bundle und hängt die Profile an. ID-Kollisionen werden umbenannt.
    @discardableResult
    func importJSON(_ json: String) throws -> [String] {
        let result = try core.importBundle(json: json)
        guard !result.profiles.isEmpty else {
            throw CoreError.message("Das Bundle enthielt keine importierbaren Profile.")
        }
        var warnings = result.warnings
        let existing = Set(profiles.map { $0.id })
        var importedActive: String?
        var imported: [SoundProfile] = []
        for var profile in result.profiles {
            profile.builtin = false
            if existing.contains(profile.id) || imported.contains(where: { $0.id == profile.id }) {
                let oldID = profile.id
                profile.id = UUID().uuidString.lowercased()
                warnings.append("Profil-ID „\(oldID)“ war schon vergeben; das importierte Profil hat eine neue ID bekommen.")
            }
            imported.append(profile)
        }
        if let wanted = result.activeProfileId, let match = imported.first(where: { $0.id == wanted }) {
            importedActive = match.id
        }
        pushUndo()
        profiles.append(contentsOf: imported)
        if let id = importedActive {
            activeProfileID = id
        }
        lastMessage = "\(imported.count) Profil(e) importiert."
        lastWarnings = warnings
        save()
        bumpRevision()
        return warnings
    }
}
