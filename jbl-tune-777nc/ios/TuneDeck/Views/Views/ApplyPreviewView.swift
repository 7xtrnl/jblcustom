import SwiftUI

struct ApplyPreviewView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var store: ProfileStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let plan = app.writePlan {
                        lockCard(plan)
                        intentsSection(plan)
                        stepsSection(plan)
                        FootnoteText("Alle Schreibformate stammen aus der PairFree-Dokumentation für Airoha-Modelle. Am Tune 777NC wurde noch kein Schreibbefehl ausgeführt. Deshalb bleibt das Gate gesperrt, bis einzelne Gerätetests mit Backup, Readback und Rückweg belegt sind.")
                    } else {
                        Card {
                            Text("Kein Schreibplan geladen.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(StudioBackground())
            .navigationTitle("Vorschau")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { app.cancelPreview() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button {
                        app.confirmApplyBlocked()
                    } label: {
                        Label("Anwenden – gesperrt", systemImage: "lock.fill")
                    }
                    .buttonStyle(LockedButtonStyle())
                    .accessibilityHint("Schreiben ist gesperrt; es wird nichts an das Gerät gesendet.")

                    Text("Schreiben ist gesperrt (write_not_verified). Es wird nichts an das Gerät gesendet.")
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Theme.backgroundBottom.opacity(0.92))
            }
        }
    }

    private func lockCard(_ plan: WritePlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "lock.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.warn)
                    .frame(width: 52, height: 52)
                    .background(Theme.warn.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.warn.opacity(0.4), lineWidth: 1)
                    )
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.title)
                        .font(.headline)
                    HStack(spacing: 6) {
                        Pill(text: "GATE: \(plan.reason.uppercased())", color: Theme.warn)
                        Pill(text: plan.allowed ? "ERLAUBT" : "ALLES GESPERRT", color: plan.allowed ? Theme.danger : Theme.warn)
                    }
                }
            }
            Text(plan.message)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            if let name = store.activeProfile?.name {
                HStack(spacing: 6) {
                    Text("Profil:")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                    Text(name)
                        .font(.caption.weight(.semibold))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Theme.warn.opacity(0.12), Theme.warn.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                .stroke(Theme.warn.opacity(0.4), lineWidth: 1)
        )
    }

    private func intentsSection(_ plan: WritePlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Profil gegen Gerätestand", trailing: store.activeProfile?.name)
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(plan.intents) { intent in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(intent.label)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Pill(
                                    text: intent.differs ? "ANDERS" : "GLEICH",
                                    color: intent.differs ? Theme.warn : Theme.muted
                                )
                            }
                            HStack(alignment: .top, spacing: 8) {
                                Text("Gerät:")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                                    .frame(width: 44, alignment: .leading)
                                Text(intent.current)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            HStack(alignment: .top, spacing: 8) {
                                Text("Profil:")
                                    .font(.caption)
                                    .foregroundStyle(Theme.secondaryText)
                                    .frame(width: 44, alignment: .leading)
                                Text(intent.target)
                                    .font(.caption)
                                    .foregroundStyle(intent.differs ? Theme.mint : Theme.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.vertical, 10)
                        if intent.id != plan.intents.last?.id {
                            Divider().overlay(Theme.cardStroke)
                        }
                    }
                }
            }
        }
    }

    private func stepsSection(_ plan: WritePlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Was ein späterer Test senden würde", trailing: "\(plan.steps.count) Schritte")
            if plan.steps.isEmpty {
                Card {
                    Text("Keine Schritte: Das Profil entspricht dem gelesenen Gerätestand. Es gäbe nichts zu schreiben – und Schreiben bleibt gesperrt.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(plan.steps) { step in
                    stepCard(step)
                }
            }
        }
    }

    private func stepCard(_ step: WriteStep) -> some View {
        let planned = step.status == "geplant_nicht_gesendet"
        let tint = planned ? Theme.mint : Theme.warn
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    Text("\(step.order). \(step.label)")
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Pill(text: Fmt.stepStatus(step.status).uppercased(), color: tint)
                }
                HStack(spacing: 6) {
                    Text("Befehl")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                    Text(step.cmdId)
                        .font(.caption.monospaced())
                        .foregroundStyle(.primary)
                }
                if let frame = step.frameHex {
                    Text(frame)
                        .font(.caption.monospaced())
                        .foregroundStyle(Theme.mint)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                } else {
                    Text("Rahmen nicht berechenbar – wird nicht gebaut.")
                        .font(.caption.monospaced())
                        .foregroundStyle(Theme.secondaryText)
                }
                Text("Quelle: \(Fmt.evidence(step.evidence))")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                Text(step.note)
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
