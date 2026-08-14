import InnerTube
import SwiftUI

/// Adaptive grid used by every "wall of items" screen. On iPad this fills the
/// width with 4–6 columns instead of stretching phone-sized cards.
struct ItemGrid: View {
    let items: [YTItem]
    var minimumWidth: CGFloat = 150
    let onPlay: (SongItem) -> Void

    @AppStorage(PreferenceKeys.hideExplicit) private var hideExplicit = false
    @AppStorage(PreferenceKeys.hideVideoSongs) private var hideVideoSongs = false

    private var visibleItems: [YTItem] {
        items.filterExplicit(hideExplicit).filterVideoSongs(hideVideoSongs)
    }

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minimumWidth, maximum: 240), spacing: 16)],
            alignment: .leading,
            spacing: 24
        ) {
            ForEach(visibleItems) { item in
                ItemCard(item: item, width: minimumWidth, onPlay: onPlay)
            }
        }
        .padding(.horizontal)
    }
}

struct ExploreView: View {
    @Environment(Player.self) private var player

    @State private var page: ExplorePage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let page {
                VStack(alignment: .leading, spacing: 28) {
                    if !page.newReleaseAlbums.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Neue Alben")
                                .font(.title3.weight(.semibold))
                                .padding(.horizontal)
                            ItemGrid(items: page.newReleaseAlbums.map(YTItem.album)) { song in
                                player.play(song)
                            }
                        }
                    }
                    if !page.moodAndGenres.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Stimmungen & Genres")
                                .font(.title3.weight(.semibold))
                                .padding(.horizontal)
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 170), spacing: 12)],
                                spacing: 12
                            ) {
                                ForEach(page.moodAndGenres) { mood in
                                    moodTile(mood)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.vertical, 12)
            } else if let error {
                ErrorState(message: error) { Task { await load() } }
            } else {
                LoadingState()
            }
        }
        .navigationTitle("Entdecken")
        .refreshable { await load() }
        .task { if page == nil { await load() } }
    }

    @ViewBuilder
    private func moodTile(_ mood: MoodAndGenre) -> some View {
        if let browseId = mood.endpoint?.browseId {
            NavigationLink(value: Route.browse(browseId: browseId, params: mood.endpoint?.params)) {
                Text(mood.title)
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 14)
                    .background(alignment: .leading) {
                        // YouTube ships a stripe colour per mood; using it keeps
                        // the grid recognisable next to the real client.
                        Rectangle()
                            .fill(mood.color ?? .accentColor)
                            .frame(width: 4)
                    }
                    .glassEffect(.regular, in: .rect(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
    }

    private func load() async {
        error = nil
        do {
            page = try await YouTube.shared.explore()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

extension MoodAndGenre {
    /// InnerTube sends the stripe colour as a packed ARGB integer.
    var color: Color? {
        guard let stripeColor else { return nil }
        let red = Double((stripeColor >> 16) & 0xFF) / 255
        let green = Double((stripeColor >> 8) & 0xFF) / 255
        let blue = Double(stripeColor & 0xFF) / 255
        return Color(red: red, green: green, blue: blue)
    }
}

/// Generic destination for "see all" links and mood/genre pages.
struct BrowseView: View {
    let browseId: String
    let params: String?

    @Environment(Player.self) private var player
    @State private var result: BrowseResult?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let result {
                LazyVStack(alignment: .leading, spacing: 28) {
                    ForEach(result.sections) { section in
                        if section.items.count > 8 {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(section.title)
                                    .font(.title3.weight(.semibold))
                                    .padding(.horizontal)
                                ItemGrid(items: section.items) { player.play($0) }
                            }
                        } else {
                            ShelfView(section: section) { song in
                                player.play(song, in: section.items.compactMap(\.songItem))
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            } else if let error {
                ErrorState(message: error) { Task { await load() } }
            } else {
                LoadingState()
            }
        }
        .navigationTitle(result?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { if result == nil { await load() } }
    }

    private func load() async {
        error = nil
        do {
            result = try await YouTube.shared.browse(browseId: browseId, params: params)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct ShelfGridView: View {
    let title: String
    let items: [YTItem]

    @Environment(Player.self) private var player

    var body: some View {
        ScrollView {
            ItemGrid(items: items) { song in
                player.play(song, in: items.compactMap(\.songItem))
            }
            .padding(.vertical, 12)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
