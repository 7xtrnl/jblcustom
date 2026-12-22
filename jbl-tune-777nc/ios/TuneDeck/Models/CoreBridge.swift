import Foundation

private struct CoreFailure: Decodable {
    var ok: Bool
    var error: String?
}

enum CoreError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        }
    }
}

/// Dünne Brücke zum Rust-Kern `tunecore` (C-Schnittstelle, JSON).
/// Alle Methoden sind synchron und rein lokal; es gibt keine Netzwerkzugriffe.
final class CoreBridge {
    static let shared = CoreBridge()

    private init() {}

    // MARK: Aufruf-Helfer

    private func call(_ pointer: UnsafeMutablePointer<CChar>?) -> String {
        guard let pointer = pointer else {
            return "{\"ok\":false,\"error\":\"Keine Antwort vom Kern.\"}"
        }
        defer { tunecore_free_string(pointer) }
        return String(cString: pointer)
    }

    private func decode<T: Decodable>(_ type: T.Type, from json: String) throws -> T {
        guard let data = json.data(using: .utf8) else {
            throw CoreError.message("Ungültige Antwort des Kerns.")
        }
        if let failure = try? JSONDecoder().decode(CoreFailure.self, from: data), !failure.ok {
            throw CoreError.message(failure.error ?? "Unbekannter Fehler im Kern.")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw CoreError.message("Kernantwort passt nicht zum Datenmodell: \(error.localizedDescription)")
        }
    }

    private func encode<T: Encodable>(_ value: T) throws -> String {
        do {
            let data = try JSONEncoder().encode(value)
            guard let text = String(data: data, encoding: .utf8) else {
                throw CoreError.message("JSON konnte nicht als Text kodiert werden.")
            }
            return text
        } catch let error as CoreError {
            throw error
        } catch {
            throw CoreError.message("JSON konnte nicht erzeugt werden: \(error.localizedDescription)")
        }
    }

    // MARK: Kernfunktionen

    func version() -> String {
        call(tunecore_version())
    }

    func readPlan() -> [ReadRequest] {
        let json = call(tunecore_read_plan_json())
        let envelope = try? decode(RequestsEnvelope.self, from: json)
        return envelope?.requests ?? []
    }

    func sampleProfiles() -> [SoundProfile] {
        let json = call(tunecore_sample_profiles_json())
        let envelope = try? decode(ProfilesEnvelope.self, from: json)
        return envelope?.profiles ?? []
    }

    func sampleSnapshot() throws -> DeviceSnapshot {
        let json = call(tunecore_sample_snapshot_json())
        let envelope = try decode(SnapshotEnvelope.self, from: json)
        guard let snapshot = envelope.snapshot else {
            throw CoreError.message("Beispiel-Snapshot fehlt.")
        }
        return snapshot
    }

    func normalize(_ profile: SoundProfile) throws -> (profile: SoundProfile, changes: [ProfileChange]) {
        let input = try encode(profile)
        let json = input.withCString { call(tunecore_normalize_profile_json($0)) }
        let envelope = try decode(NormalizeEnvelope.self, from: json)
        guard let normalized = envelope.profile else {
            throw CoreError.message("Normalisiertes Profil fehlt.")
        }
        return (normalized, envelope.changes ?? [])
    }

    func compareProfiles(_ a: SoundProfile, _ b: SoundProfile) throws -> [ProfileDifference] {
        let aJson = try encode(a)
        let bJson = try encode(b)
        let json = aJson.withCString { aPtr in
            bJson.withCString { bPtr in
                call(tunecore_compare_profiles_json(aPtr, bPtr))
            }
        }
        let envelope = try decode(CompareEnvelope.self, from: json)
        return envelope.differences ?? []
    }

    func exportBundle(
        profiles: [SoundProfile],
        activeProfileId: String?,
        snapshot: DeviceSnapshot?,
        exportedAt: Date = Date()
    ) throws -> ProfileBundle {
        let profilesJson = try encode(profiles)
        let snapshotJson: String? = try snapshot.map { try encode($0) }
        let stamp = ISO8601DateFormatter().string(from: exportedAt)
        let json = profilesJson.withCString { profilesPtr in
            activeProfileId.withOptionalCString { activePtr in
                snapshotJson.withOptionalCString { snapshotPtr in
                    stamp.withCString { stampPtr in
                        call(tunecore_export_bundle_json(profilesPtr, activePtr, snapshotPtr, stampPtr))
                    }
                }
            }
        }
        let envelope = try decode(BundleEnvelope.self, from: json)
        guard let bundle = envelope.bundle else {
            throw CoreError.message("Bundle fehlt in der Kernantwort.")
        }
        return bundle
    }

    func importBundle(json: String) throws -> (profiles: [SoundProfile], activeProfileId: String?, warnings: [String]) {
        let response = json.withCString { call(tunecore_import_bundle_json($0)) }
        let envelope = try decode(ImportEnvelope.self, from: response)
        return (envelope.profiles ?? [], envelope.activeProfileId, envelope.warnings ?? [])
    }

    func decodePayloads(_ payloads: [String: [String]], source: String, capturedAt: String) throws -> DeviceSnapshot {
        let payloadsJson = try encode(payloads)
        let json = payloadsJson.withCString { payloadsPtr in
            source.withCString { sourcePtr in
                capturedAt.withCString { capturedPtr in
                    call(tunecore_decode_payloads_json(payloadsPtr, sourcePtr, capturedPtr))
                }
            }
        }
        let envelope = try decode(SnapshotEnvelope.self, from: json)
        guard let snapshot = envelope.snapshot else {
            throw CoreError.message("Snapshot fehlt in der Kernantwort.")
        }
        return snapshot
    }

    func decodeEvidence(json: String) throws -> DeviceSnapshot {
        let response = json.withCString { call(tunecore_decode_evidence_json($0)) }
        let envelope = try decode(SnapshotEnvelope.self, from: response)
        guard let snapshot = envelope.snapshot else {
            throw CoreError.message("Snapshot fehlt in der Kernantwort.")
        }
        return snapshot
    }

    func writePlan(profile: SoundProfile, snapshot: DeviceSnapshot) throws -> WritePlan {
        let profileJson = try encode(profile)
        let snapshotJson = try encode(snapshot)
        let json = profileJson.withCString { profilePtr in
            snapshotJson.withCString { snapshotPtr in
                call(tunecore_write_plan_json(profilePtr, snapshotPtr))
            }
        }
        let envelope = try decode(PlanEnvelope.self, from: json)
        guard let plan = envelope.plan else {
            throw CoreError.message("Schreibplan fehlt in der Kernantwort.")
        }
        return plan
    }
}

private extension Optional where Wrapped == String {
    func withOptionalCString<R>(_ body: (UnsafePointer<CChar>?) -> R) -> R {
        switch self {
        case .some(let text):
            return text.withCString { body($0) }
        case .none:
            return body(nil)
        }
    }
}
