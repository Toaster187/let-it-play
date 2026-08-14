import InnerTube
import SwiftUI

/// Shared header for album and playlist pages: large artwork next to the
/// metadata on iPad, stacked on iPhone.
struct DetailHeader<Actions: View>: View {
    let title: String
    let subtitle: String?
    let detail: String?
    let thumbnail: String?
    @ViewBuilder let actions: Actions

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if sizeClass == .regular {
            HStack(alignment: .bottom, spacing: 28) {
                Artwork(url: thumbnail, size: 240)
                VStack(alignment: .leading, spacing: 10) {
                    text(alignment: .leading)
                    actions
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal)
        } else {
            VStack(spacing: 16) {
                Artwork(url: thumbnail, size: 220)
                text(alignment: .center)
                actions
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
        }
    }

    private func text(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 6) {
            Text(title)
                .font(.title.bold())
                .multilineTextAlignment(alignment == .center ? .center : .leading)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
    }
}

struct PlayShuffleButtons: View {
    let play: () -> Void
    let shuffle: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button(action: play) {
                    Label("Abspielen", systemImage: "play.fill")
                        .frame(maxWidth: 180)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)

                Button(action: shuffle) {
                    Label("Zufall", systemImage: "shuffle")
                        .frame(maxWidth: 140)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glass)
            }
        }
        .controlSize(.large)
    }
}

struct AlbumView: View {
    let browseId: String

    @Environment(Player.self) private var player
    @State private var page: AlbumPage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let page {
                VStack(alignment: .leading, spacing: 24) {
                    DetailHeader(
                        title: page.album.title,
                        subtitle: page.album.artistsText,
                        detail: detailText(for: page),
                        thumbnail: page.album.thumbnail
                    ) {
                        PlayShuffleButtons {
                            player.setQueue(page.songs, startingAt: 0, playlistId: page.album.playlistId)
                        } shuffle: {
                            if !player.isShuffled { player.toggleShuffle() }
                            player.setQueue(page.songs, startingAt: 0, playlistId: page.album.playlistId)
                        }
                    }

                    LazyVStack(spacing: 4) {
                        ForEach(Array(page.songs.enumerated()), id: \.element.id) { index, song in
                            SongRow(song: song, showArtwork: false, trackNumber: index + 1) {
                                player.setQueue(
                                    page.songs,
                                    startingAt: index,
                                    playlistId: page.album.playlistId
                                )
                            }
                            .padding(.horizontal)
                        }
                    }

                    if let description = page.album.description {
                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }

                    if !page.otherVersions.isEmpty {
                        ShelfView(
                            section: HomePage.Section(
                                title: "Andere Versionen",
                                label: nil,
                                thumbnail: nil,
                                endpoint: nil,
                                items: page.otherVersions.map(YTItem.album)
                            )
                        ) { player.play($0) }
                    }
                }
                .padding(.vertical, 16)
            } else if let error {
                ErrorState(message: error) { Task { await load() } }
            } else {
                LoadingState()
            }
        }
        .navigationTitle(page?.album.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { if page == nil { await load() } }
    }

    private func detailText(for page: AlbumPage) -> String {
        var parts: [String] = []
        if let year = page.album.year { parts.append("\(year)") }
        parts.append("\(page.songs.count) Titel")
        if let duration = page.duration { parts.append(duration.formattedDuration) }
        return parts.joined(separator: " • ")
    }

    private func load() async {
        error = nil
        do {
            page = try await YouTube.shared.album(browseId: browseId)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct PlaylistView: View {
    let playlistId: String

    @Environment(Player.self) private var player
    @State private var page: PlaylistPage?
    @State private var error: String?
    @State private var isLoadingMore = false

    var body: some View {
        ScrollView {
            if let page {
                VStack(alignment: .leading, spacing: 24) {
                    DetailHeader(
                        title: page.playlist.title,
                        subtitle: page.playlist.author?.name,
                        detail: page.playlist.songCountText,
                        thumbnail: page.playlist.thumbnail ?? page.songs.first?.thumbnail
                    ) {
                        PlayShuffleButtons {
                            player.setQueue(page.songs, startingAt: 0, playlistId: playlistId)
                        } shuffle: {
                            if !player.isShuffled { player.toggleShuffle() }
                            player.setQueue(page.songs, startingAt: 0, playlistId: playlistId)
                        }
                    }

                    if let description = page.description, !description.isEmpty {
                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }

                    LazyVStack(spacing: 4) {
                        ForEach(Array(page.songs.enumerated()), id: \.element.id) { index, song in
                            SongRow(song: song) {
                                player.setQueue(page.songs, startingAt: index, playlistId: playlistId)
                            }
                            .padding(.horizontal)
                        }
                        if page.songsContinuation != nil {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                                .task { await loadMore() }
                        }
                    }
                }
                .padding(.vertical, 16)
            } else if let error {
                ErrorState(message: error) { Task { await load() } }
            } else {
                LoadingState()
            }
        }
        .navigationTitle(page?.playlist.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { if page == nil { await load() } }
    }

    private func load() async {
        error = nil
        do {
            page = try await YouTube.shared.playlist(playlistId: playlistId)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard !isLoadingMore, let continuation = page?.songsContinuation else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        guard let (songs, next) = try? await YouTube.shared.playlistContinuation(continuation) else {
            page?.songsContinuation = nil
            return
        }
        page?.songs.append(contentsOf: songs)
        page?.songsContinuation = next
    }
}

struct ArtistView: View {
    let browseId: String

    @Environment(Player.self) private var player
    @State private var page: ArtistPage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let page {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(spacing: 16) {
                        Artwork(url: page.artist.thumbnail, size: 200, circular: true)
                        VStack(spacing: 6) {
                            Text(page.artist.title)
                                .font(.title.bold())
                            if let subscribers = page.subscribers {
                                Text(subscribers)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if let radio = page.artist.radioEndpoint ?? page.artist.playEndpoint {
                            PlayShuffleButtons {
                                player.startRadio(endpoint: radio)
                            } shuffle: {
                                if !player.isShuffled { player.toggleShuffle() }
                                player.startRadio(endpoint: page.artist.shuffleEndpoint ?? radio)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)

                    ForEach(page.sections) { section in
                        ShelfView(section: section) { song in
                            player.play(song, in: section.items.compactMap(\.songItem))
                        }
                    }

                    if let description = page.description {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Über").font(.title3.weight(.semibold))
                            Text(description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.vertical, 16)
            } else if let error {
                ErrorState(message: error) { Task { await load() } }
            } else {
                LoadingState()
            }
        }
        .navigationTitle(page?.artist.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { if page == nil { await load() } }
    }

    private func load() async {
        error = nil
        do {
            page = try await YouTube.shared.artist(browseId: browseId)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
