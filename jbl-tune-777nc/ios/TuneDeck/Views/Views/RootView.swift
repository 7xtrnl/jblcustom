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
        .tint(Theme.mint)
        .overlay(alignment: .top) {
            if app.showingBanner, let text = app.bannerText {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Theme.mint)
                    Text(text)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.mint.opacity(0.35), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { app.showingBanner = false }
                .accessibilityAddTraits(.isButton)
            }
        }
        .sheet(isPresented: $app.isPreviewing) {
            ApplyPreviewView()
        }
    }
}
