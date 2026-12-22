import SwiftUI

enum AppTab: Hashable {
    case start, sound, profiles, device
}

struct RootView: View {
    @EnvironmentObject private var app: AppModel
    @State private var tab: AppTab = .start

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                StartView(tab: $tab)
            }
            .tabItem { Label("Start", systemImage: "house.fill") }
            .tag(AppTab.start)

            NavigationStack {
                SoundView()
            }
            .tabItem { Label("Klang", systemImage: "slider.horizontal.3") }
            .tag(AppTab.sound)

            NavigationStack {
                ProfilesView()
            }
            .tabItem { Label("Profile", systemImage: "square.stack.3d.up.fill") }
            .tag(AppTab.profiles)

            NavigationStack {
                DeviceView()
            }
            .tabItem { Label("Gerät", systemImage: "dot.radiowaves.left.and.right") }
            .tag(AppTab.device)
        }
        .tint(Theme.accent)
        .overlay(alignment: .top) {
            if app.showingBanner, let text = app.bannerText {
                Text(text)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.mint.opacity(0.35), lineWidth: 1)
                    )
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { app.showingBanner = false }
            }
        }
        .sheet(isPresented: $app.isPreviewing) {
            ApplyPreviewView()
        }
    }
}
