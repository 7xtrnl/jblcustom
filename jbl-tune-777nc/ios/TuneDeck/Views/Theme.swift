import SwiftUI

enum Theme {
    static let accent = Color("AccentColor")
    static let background = Color(red: 0.035, green: 0.055, blue: 0.10)
    static let card = Color.white.opacity(0.06)
    static let cardStroke = Color.white.opacity(0.10)
    static let mint = Color(red: 0.35, green: 0.86, blue: 0.73)
    static let warn = Color(red: 1.0, green: 0.64, blue: 0.32)
    static let danger = Color(red: 1.0, green: 0.42, blue: 0.42)
    static let muted = Color.white.opacity(0.55)
}

struct Card<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
    }
}

struct Pill: View {
    let text: String
    var color: Color = Theme.mint

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }
}

struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.trailing)
        }
    }
}

struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 2)
    }
}

struct FootnoteText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Formatierung für die Anzeige (deutsche Schreibweise, Einheiten wie am Gerät gelesen).
enum Fmt {
    static func gain(_ value: Double) -> String {
        String(format: "%+.1f dB", value).replacingOccurrences(of: "-", with: "−")
    }

    static func gainPlain(_ value: Double) -> String {
        String(format: "%+.1f", value).replacingOccurrences(of: "-", with: "−")
    }

    static func freq(_ hz: Double) -> String {
        if hz >= 1000 {
            let k = hz / 1000
            if k == k.rounded() {
                return String(format: "%.0f kHz", k)
            }
            return String(format: "%.1f kHz", k)
        }
        return String(format: "%.0f Hz", hz)
    }

    static func q(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    static func db2(_ value: Double) -> String {
        String(format: "%.2f dB", value).replacingOccurrences(of: "-", with: "−")
    }

    static func onOff(_ value: Bool) -> String {
        value ? "An" : "Aus"
    }

    static func noise(_ mode: String) -> String {
        switch mode {
        case "off": return "Aus"
        case "anc": return "ANC"
        case "ambientAware": return "Ambient Aware"
        case "talkThru": return "TalkThru"
        default: return mode
        }
    }

    static func smartAv(_ mode: String) -> String {
        switch mode {
        case "normal": return "Normal"
        case "audio": return "Audio"
        case "video": return "Video"
        default: return mode
        }
    }

    static func assistant(_ code: String) -> String {
        switch code {
        case "phone": return "Telefon"
        case "google": return "Google Assistant"
        default: return code
        }
    }

    static func vaLevel(_ level: Int) -> String {
        switch level {
        case 1: return "Niedrig"
        case 2: return "Mittel"
        case 3: return "Hoch"
        default: return "\(level)"
        }
    }

    static func balance(_ level: Int) -> String {
        level == 100 ? "Mitte (100)" : "Stufe \(level)"
    }

    static func source(_ source: String) -> String {
        switch source {
        case "sample": return "Beispiel (Leseprobe 21.12.2026)"
        case "live": return "Live-Leseprobe"
        case "evidence": return "Evidenzdatei"
        default: return source
        }
    }

    static func stepStatus(_ status: String) -> String {
        switch status {
        case "geplant_nicht_gesendet": return "geplant · nicht gesendet"
        case "nicht_berechenbar": return "nicht berechenbar"
        default: return status
        }
    }

    static func evidence(_ evidence: String) -> String {
        switch evidence {
        case "pairfree_doku_ab1568_nicht_am_geraet_getestet":
            return "PairFree-Doku, AB1568-Format · nicht am Gerät getestet"
        case "pairfree_doku_777nc_nicht_am_geraet_getestet":
            return "PairFree-Doku für 777NC · nicht am Gerät getestet"
        case "nicht_implementiert":
            return "nicht implementiert"
        default:
            return evidence
        }
    }

    static func eqGainsSummary(_ bands: [EqBand]) -> String {
        bands.map { gainPlain($0.gainDb) }.joined(separator: " / ")
    }

    static func eqGainsSummary(_ bands: [EqBandUi]) -> String {
        bands.map { gainPlain($0.gainDb) }.joined(separator: " / ")
    }
}
