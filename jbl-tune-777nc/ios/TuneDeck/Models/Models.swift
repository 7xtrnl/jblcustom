import Foundation

// MARK: - Profil

struct EqBand: Codable, Equatable, Identifiable {
    var enabled: Bool
    var frequencyHz: Double
    var gainDb: Double
    var q: Double
    var id: Double { frequencyHz }
}

struct DeviceSettings: Codable, Equatable {
    var noiseMode: String
    var autoOffEnabled: Bool
    var autoOffMinutes: Int
    var voiceAwareEnabled: Bool
    var voiceAwareLevel: Int
    var spokenPrompts: Bool
    var assistant: String
    var balanceLevel: Int
    var safeSound: Bool
    var smartAvMode: String
}

struct SoundProfile: Codable, Equatable, Identifiable {
    var schemaVersion: Int
    var id: String
    var name: String
    var description: String
    var builtin: Bool
    var eq: [EqBand]
    var masterGainDb: Double
    var settings: DeviceSettings
}

struct ProfileChange: Codable, Equatable {
    var field: String
    var message: String
}

struct ProfileDifference: Codable, Equatable, Identifiable {
    var field: String
    var label: String
    var a: String
    var b: String
    var id: String { field }
}

struct ProfileBundle: Codable {
    var schemaVersion: Int
    var app: String
    var exportedAt: String
    var profiles: [SoundProfile]
    var activeProfileId: String?
    var deviceSnapshot: DeviceSnapshot?
}

// MARK: - Leseplan & Geräte-Snapshot

struct ReadRequest: Codable, Equatable, Identifiable {
    var key: String
    var label: String
    var group: String
    var cmdId: String
    var payloadHex: String
    var frameHex: String
    var note: String
    var id: String { key }
}

struct NoiseState: Codable, Equatable {
    var filter: Int
    var label: String
    var labelText: String
    var ancLevel: Int?
    var aaLevel: Int?
}

struct AutoOffState: Codable, Equatable {
    var enabled: Bool
    var seconds: Int
    var minutes: Int
    var minutesLabel: String
    var consistent: Bool
}

struct VoiceAwareState: Codable, Equatable {
    var enabled: Bool
    var level: Int
    var levelLabel: String
}

struct PromptsState: Codable, Equatable {
    var spoken: Bool
    var raw: Int
    var label: String
}

struct AssistantState: Codable, Equatable {
    var raw: Int
    var code: String
    var label: String
}

struct SmartAvState: Codable, Equatable {
    var key: Int
    var aac: Int
    var sbc: Int
    var latency1: Int
    var latency2: Int
    var profile: String
    var profileLabel: String
    var matchesDocumented: Bool
}

struct BalanceState: Codable, Equatable {
    var on: Bool
    var level: Int
    var centered: Bool
    var label: String
}

struct EqGroupEntry: Codable, Equatable, Identifiable {
    var kind: Int
    var key: String
    var id: String { "\(key)-\(kind)" }
}

struct EqGroup: Codable, Equatable, Identifiable {
    var index: Int
    var entries: [EqGroupEntry]
    var recordKey: String
    var customSlot: Int?
    var preset: Bool
    var category: Int
    var id: Int { index }
}

struct EqBandUi: Codable, Equatable, Identifiable {
    var enabled: Bool
    var bandType: Int
    var frequencyHz: Double
    var gainDb: Double
    var bandwidthHz: Double
    var q: Double
    var id: Double { frequencyHz }
}

struct EqExtra: Codable, Equatable {
    var category: Int
    var payloadId: Int
    var sampleRateHz: Int
    var bandCount: Int
    var masterGainDb: Double
    var categoryKind: String
    var categoryLabel: String
}

struct CustomSlot: Codable, Equatable, Identifiable {
    var slot: Int
    var uiPresent: Bool
    var rescaleFlag: Int?
    var bands: [EqBandUi]
    var extra: EqExtra?
    var peakDb: Double?
    var listedInSubset: Bool
    var groupIndex: Int?
    var active: Bool
    var categoryKind: String
    var categoryLabel: String
    var id: Int { slot }
}

struct EqState: Codable, Equatable {
    var audioPathKey: String?
    var audioPathEntries: [EqGroupEntry]
    var subsetKey: String?
    var groups: [EqGroup]
    var runningGroup: Int?
    var runningCustomSlot: Int?
    var customSlots: [CustomSlot]
}

struct DeviceSnapshot: Codable, Equatable {
    var source: String
    var capturedAt: String
    var chip: String?
    var chipFamily: String?
    var nvdmVersion: Int?
    var modelPrefix: String?
    var modelNameField: String?
    var firmware: String?
    var batteryPercent: Int?
    var batteryRole: Int?
    var noise: NoiseState?
    var aaLevel: Int?
    var autoOff: AutoOffState?
    var voiceAware: VoiceAwareState?
    var prompts: PromptsState?
    var assistant: AssistantState?
    var smartAv: SmartAvState?
    var balance: BalanceState?
    var safeSound: Bool?
    var eq: EqState
    var warnings: [String]
    var missing: [String]
}

// MARK: - Schreibplan (nur Vorschau, immer gesperrt)

struct SettingIntent: Codable, Equatable, Identifiable {
    var field: String
    var label: String
    var current: String
    var target: String
    var differs: Bool
    var id: String { field }
}

struct WriteStep: Codable, Equatable, Identifiable {
    var order: Int
    var group: String
    var label: String
    var cmdId: String
    var frameHex: String?
    var status: String
    var evidence: String
    var note: String
    var id: Int { order }
}

struct WritePlan: Codable, Equatable {
    var allowed: Bool
    var reason: String
    var title: String
    var message: String
    var intents: [SettingIntent]
    var steps: [WriteStep]
}

// MARK: - Antwort-Hüllen des Kerns

struct ProfilesEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var profiles: [SoundProfile]?
}

struct SnapshotEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var snapshot: DeviceSnapshot?
}

struct RequestsEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var requests: [ReadRequest]?
}

struct NormalizeEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var profile: SoundProfile?
    var changes: [ProfileChange]?
}

struct CompareEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var differences: [ProfileDifference]?
}

struct BundleEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var bundle: ProfileBundle?
}

struct ImportEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var profiles: [SoundProfile]?
    var activeProfileId: String?
    var warnings: [String]?
}

struct PlanEnvelope: Decodable {
    var ok: Bool
    var error: String?
    var plan: WritePlan?
}
