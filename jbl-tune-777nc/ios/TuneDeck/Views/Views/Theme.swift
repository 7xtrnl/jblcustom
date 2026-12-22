import SwiftUI

/// Design-Tokens und wiederverwendbare Komponenten für das „Dark Studio“-Design.
enum Theme {
    static let accent = Color("AccentColor")
    static let backgroundTop = Color(red: 0.043, green: 0.075, blue: 0.133)   // #0B1322
    static let backgroundBottom = Color(red: 0.024, green: 0.043, blue: 0.086) // #060B16
    static let card = Color.white.opacity(0.055)
    static let cardRaised = Color.white.opacity(0.08)
    static let cardStroke = Color.white.opacity(0.09)
    static let mint = Color(red: 0.349, green: 0.863, blue: 0.733)            // #59DCBB
    static let warn = Color(red: 1.0, green: 0.639, blue: 0.322)               // #FFA352
    static let danger = Color(red: 1.0, green: 0.420, blue: 0.420)             // #FF6B6B
    static let muted = Color.white.opacity(0.50)
    static let secondaryText = Color.white.opacity(0.62)

    static let radiusCard: CGFloat = 18
    static let radiusControl: CGFloat = 12
}

// MARK: - Hintergrund

/// Ruhiger, vertikaler Nacht-Verlauf mit einem dezenten Mint-Glow oben.
struct StudioBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.backgroundTop, Theme.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Theme.mint.opacity(0.10), .clear],
                center: UnitPoint(x: 0.5, y: -0.15),
                startRadius: 0,
                endRadius: 420
            )
            RadialGradient(
                colors: [Theme.warn.opacity(0.04), .clear],
                center: UnitPoint(x: 0.85, y: 1.05),
                startRadius: 0,
                endRadius: 380
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Karten & Basis-Komponenten

struct Card<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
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
            .tracking(0.4)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.16), in: Capsule())
            .overlay(
                Capsule().stroke(color.opacity(0.35), lineWidth: 0.5)
            )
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
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.primary)
        }
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(1.0)
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 8)
            if let trailing = trailing {
                Text(trailing)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
        }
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
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Buttons

/// Primärbutton: Mint, dunkle Schrift.
struct PrimaryButtonStyle: ButtonStyle {
    var disabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(red: 0.02, green: 0.05, blue: 0.04))
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(
                Theme.mint.opacity(disabled ? 0.30 : (configuration.isPressed ? 0.75 : 1.0)),
                in: RoundedRectangle(cornerRadius: Theme.radiusControl, style: .continuous)
            )
            .scaleEffect(configuration.isPressed && !disabled ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Sekundärbutton: dezenter Outline in Kartentönung.
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.mint
    var disabled: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(disabled ? Theme.muted : tint)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(
                Theme.cardRaised,
                in: RoundedRectangle(cornerRadius: Theme.radiusControl, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusControl, style: .continuous)
                    .stroke((disabled ? Theme.muted : tint).opacity(0.4), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed && !disabled ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Sperrbutton: warmes Orange, immer mit Schloss-Charakter.
struct LockedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(red: 0.16, green: 0.08, blue: 0.02))
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 16)
            .background(
                Theme.warn.opacity(configuration.isPressed ? 0.75 : 1.0),
                in: RoundedRectangle(cornerRadius: Theme.radiusControl, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusControl, style: .continuous)
                    .stroke(Theme.warn.opacity(0.6), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Kleine Sprechblase mit Statuspunkt, z. B. für den Verbindungszustand.
struct StatusDot: View {
    let color: Color
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay(
                Circle().stroke(color.opacity(0.5), lineWidth: 3)
            )
    }
}

/// Dezente EQ-Balken aus den 10 Bandwerten eines Profils (nur aus vorliegenden Daten).
/// Positiv = nach oben, negativ = nach unten, Mitte = 0 dB.
struct EqMiniBars: View {
    let bands: [EqBand]

    var body: some View {
        GeometryReader { geo in
            let mid = geo.size.height / 2
            let count = max(bands.count, 1)
            let slot = geo.size.width / CGFloat(count)
            ZStack {
                Rectangle()
                    .fill(Theme.cardStroke)
                    .frame(height: 1)
                HStack(alignment: .center, spacing: 2) {
                    ForEach(bands.indices, id: \.self) { index in
                        let band = bands[index]
                        let normalized = max(-1, min(1, band.gainDb / 6))
                        let height = max(3, mid * abs(normalized) * 1.7)
                        Capsule()
                            .fill(barColor(band, normalized: normalized))
                            .frame(width: max(3, slot - 3), height: height)
                    }
                }
            }
        }
        .frame(height: 48)
        .accessibilityHidden(true)
    }

    private func barColor(_ band: EqBand, normalized: Double) -> Color {
        guard band.enabled else { return Color.white.opacity(0.15) }
        return normalized >= 0 ? Theme.mint : Theme.mint.opacity(0.55)
    }
}

// MARK: - Formatierung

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
