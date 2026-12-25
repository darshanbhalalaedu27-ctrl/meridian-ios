#if os(iOS)
import SwiftUI
import StrandDesign

/// Primary Meridian 1.0 iOS navigation shell: 4 calm rooms (`Now`, `Night`, `Move`, `Mind`)
/// with persistent Mind mini-player, full-screen Zen Space Metal fluid overlay, and active
/// Strength session bar.
struct MeridianShellView: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var liftSession: LiftSessionController
    @ObservedObject private var mind = MeridianMindPlayer.shared

    @State private var selectedTab: Int = 0
    @State private var tabPaths: [NavigationPath] = Array(repeating: NavigationPath(), count: 4)
    @State private var showZenSpace = false

    private var tabSelection: Binding<Int> {
        Binding(
            get: { selectedTab },
            set: { tag in
                if tag == selectedTab {
                    if !tabPaths[tag].isEmpty {
                        tabPaths[tag] = NavigationPath()
                    }
                    Task { await repo.refresh() }
                } else {
                    selectedTab = tag
                }
            }
        )
    }

    var body: some View {
        TabView(selection: tabSelection) {
            roomStack(index: 0) {
                MeridianNowView()
            }
            .tabItem { Label("Now", systemImage: "scope") }
            .tag(0)

            roomStack(index: 1) {
                MeridianNightView()
            }
            .tabItem { Label("Night", systemImage: "moon.stars.fill") }
            .tag(1)

            roomStack(index: 2) {
                MeridianMoveView()
            }
            .tabItem { Label("Move", systemImage: "figure.run") }
            .tag(2)

            roomStack(index: 3) {
                MeridianMindView(onOpenZen: { showZenSpace = true })
            }
            .tabItem { Label("Mind", systemImage: "sparkles") }
            .tag(3)
        }
        .tint(MeridianAuraPreset.lime)
        .preferredColorScheme(.dark)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if mind.now != nil && !mind.presentFullPlayer {
                    MeridianMindMiniPlayerBar()
                        .padding(.horizontal, 14)
                }
                if liftSession.isActive {
                    LiftSessionBar()
                        .padding(.horizontal, 14)
                }
            }
            .padding(.bottom, (mind.now != nil || liftSession.isActive) ? 56 : 0)
        }
        .sheet(isPresented: $mind.presentFullPlayer) {
            MeridianMindPlayerSheet()
        }
        .sheet(isPresented: $liftSession.isPresented) {
            LiftSessionView { }
        }
        .fullScreenCover(isPresented: $showZenSpace) {
            MeridianZenSpaceView {
                showZenSpace = false
            }
        }
        .task {
            await repo.refresh()
        }
    }

    private func roomStack<Content: View>(index: Int, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack(path: $tabPaths[index]) {
            content()
                .toolbar(.hidden, for: .navigationBar)
                .meridianRouteDestinations(onOpenZen: { showZenSpace = true })
        }
    }
}
#endif
