import InnerTube
import SwiftUI

enum AppTab: Hashable {
    case home, explore, library, search
}

struct RootView: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        switch session.state {
        case .restoring:
            VStack(spacing: 16) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                ProgressView()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
        case .signedOut:
            WelcomeView()
        case .signedIn:
            MainTabView()
        }
    }
}

struct MainTabView: View {
    @Environment(Player.self) private var player
    @State private var selection: AppTab = .home
    @State private var isShowingNowPlaying = false

    var body: some View {
        TabView(selection: $selection) {
            Tab("Start", systemImage: "house", value: AppTab.home) {
                TabStack { HomeView() }
            }
            Tab("Entdecken", systemImage: "square.grid.2x2", value: AppTab.explore) {
                TabStack { ExploreView() }
            }
            Tab("Mediathek", systemImage: "music.note.list", value: AppTab.library) {
                TabStack { LibraryView() }
            }
            Tab(value: AppTab.search, role: .search) {
                TabStack { SearchView() }
            }
        }
        // On iPad this becomes a sidebar (and can be collapsed back into a tab
        // bar by the user); on iPhone it stays a tab bar. One declaration,
        // both idioms.
        .tabViewStyle(.sidebarAdaptable)
        // iOS 26: the tab bar shrinks out of the way while scrolling down.
        .tabBarMinimizeBehavior(.onScrollDown)
        // The system-provided slot above the tab bar — the same placement
        // Apple Music uses for its mini player, with Liquid Glass and the
        // morph into the tab bar handled for us.
        .tabViewBottomAccessory {
            MiniPlayer { isShowingNowPlaying = true }
        }
        .fullScreenCover(isPresented: $isShowingNowPlaying) {
            NowPlayingView()
        }
    }
}

/// Every tab gets its own navigation stack so back-stacks stay independent,
/// which matters on iPad where two tabs can be visible in sequence.
struct TabStack<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        NavigationStack {
            content
                .navigationDestination(for: Route.self) { route in
                    RouteView(route: route)
                }
        }
    }
}

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .album(let browseId):
            AlbumView(browseId: browseId)
        case .playlist(let playlistId):
            PlaylistView(playlistId: playlistId)
        case .artist(let browseId):
            ArtistView(browseId: browseId)
        case .browse(let browseId, let params):
            BrowseView(browseId: browseId, params: params)
        case .shelf(let title, let items):
            ShelfGridView(title: title, items: items)
        }
    }
}

struct WelcomeView: View {
    @Environment(AppSession.self) private var session
    @State private var isShowingLogin = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "play.circle.fill")
                .font(.system(size: 92))
                .foregroundStyle(.tint)
            VStack(spacing: 8) {
                Text("Let It Play")
                    .font(.largeTitle.bold())
                Text("Dein YouTube-Music-Player für iPad.")
                    .foregroundStyle(.secondary)
            }
            if let error = session.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            Spacer()
            VStack(spacing: 12) {
                Button {
                    isShowingLogin = true
                } label: {
                    Label("Mit Google anmelden", systemImage: "person.crop.circle")
                        .frame(maxWidth: 320)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)

                Text("Die Anmeldung läuft über die Google-Anmeldeseite. "
                     + "Deine Sitzung bleibt auf dem Gerät.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            .padding(.bottom, 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // Soft ambient backdrop so the glass button has something to
            // refract — flat colour makes Liquid Glass look like plain grey.
            LinearGradient(
                colors: [.pink.opacity(0.35), .purple.opacity(0.25), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $isShowingLogin) {
            LoginView()
        }
    }
}
