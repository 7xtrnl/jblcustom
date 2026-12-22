import Foundation
import Combine
import SwiftUI

/// Verbindet Profilspeicher, Bluetooth-Leseprobe und Schreibplan-Vorschau.
@MainActor
final class AppModel: ObservableObject {
    let store: ProfileStore
    let bluetooth: BluetoothManager

    @Published var isPreviewing = false
    @Published var writePlan: WritePlan?
    @Published var bannerText: String?
    @Published var showingBanner = false

    private let core = CoreBridge.shared
    private var bannerTask: Task<Void, Never>?

    init() {
        let store = ProfileStore()
        self.store = store
        self.bluetooth = BluetoothManager()
    }

    var coreVersion: String {
        core.version()
    }

    // MARK: Banner

    func showBanner(_ text: String) {
        bannerText = text
        withAnimation(.easeOut(duration: 0.2)) { showingBanner = true }
        bannerTask?.cancel()
        bannerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.25)) { self?.showingBanner = false }
        }
    }

    // MARK: Schnellaktionen

    /// Öffnet die Vorschau (Vergleich + Schreibplan). Es wird nichts gesendet.
    func prepareApply() {
        guard let profile = store.activeProfile else {
            showBanner("Kein aktives Profil vorhanden.")
            return
        }
        guard let snapshot = bluetooth.snapshot else {
            showBanner("Kein Gerätestand vorhanden. Starte eine Leseprobe oder lade den Beispiel-Snapshot.")
            return
        }
        do {
            writePlan = try core.writePlan(profile: profile, snapshot: snapshot)
            isPreviewing = true
        } catch {
            showBanner(error.localizedDescription)
        }
    }

    /// Bleibt absichtlich gesperrt: Es wird nie ein Schreibbefehl an das Gerät gesendet.
    func confirmApplyBlocked() {
        let message = writePlan?.message ?? "Schreibzugriffe sind gesperrt: nicht am Gerät verifiziert."
        isPreviewing = false
        showBanner("Nicht gesendet. \(message)")
    }

    func cancelPreview() {
        isPreviewing = false
        writePlan = nil
    }

    func undo() {
        if store.undo() {
            showBanner("Änderung rückgängig gemacht.")
        } else {
            showBanner("Nichts zum Rückgängigmachen.")
        }
    }

    func loadSampleSnapshot() {
        bluetooth.loadSampleSnapshot()
        showBanner("Beispiel-Snapshot geladen (Leseprobe 21.12.2026, kein Live-Gerät).")
    }
}
