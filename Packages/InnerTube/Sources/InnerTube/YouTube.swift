import Foundation
import os

/// The app-facing YouTube Music API: makes the request through `InnerTubeAPI`
/// and parses the response into page types. Ported from Convx
/// `innertube/YouTube.kt`.
public actor YouTube {
    public static let shared = YouTube()

    private let api = InnerTubeAPI()
    private let log = Logger(subsystem: "app.letitplay.innertube", category: "youtube")

    /// Cached per video id so scrubbing or re-entering a track does not cost
    /// another `player` round trip. googlevideo URLs are time-limited, so
    /// entries are dropped once expired.
    private var streamCache: [String: PlaybackStream] = [:]

    // MARK: - Session

    public func configure(
        cookie: String?,
        visitorData: String?,
        dataSyncId: String?,
        locale: YouTubeLocale = .current,
        useLoginForBrowse: Bool = true
    ) async {
        await api.setCookie(cookie)
        await api.setVisitorData(visitorData)
        await api.setDataSyncId(dataSyncId)
        await api.setLocale(locale)
        await api.setUseLoginForBrowse(useLoginForBrowse)
        streamCache.removeAll()
    }

    public var isLoggedIn: Bool {
        get async { await api.isLoggedIn }
    }

    /// A visitor id is required even when logged in — YouTube uses it to keep
    /// a consistent session, and a blank one degrades search and playback.
    @discardableResult
    public func refreshVisitorData() async throws -> String {
        let data = try await api.fetchVisitorData()
        await api.setVisitorData(data)
        return data
    }

    public func accountInfo() async throws -> AccountInfo {
        guard let info = try await api.accountMenu().accountInfo else {
            throw InnerTubeError.notLoggedIn
        }
        return info
    }

    // MARK: - Home / explore

    public func home(continuation: String? = nil, params: String? = nil) async throws -> HomePage {
        if let continuation {
            return HomePage.parseContinuation(try await api.browse(continuation: continuation))
        }
        return HomePage.parse(try await api.browse(browseId: "FEmusic_home", params: params))
    }

    public func explore() async throws -> ExplorePage {
        let response = try await api.browse(browseId: "FEmusic_explore")
        let contents = response.contents?.singleColumnBrowseResultsRenderer?.sectionList()?.contents ?? []

        func shelf(forBrowseId browseId: String) -> MusicCarouselShelfRenderer? {
            contents.first {
                $0.musicCarouselShelfRenderer?.header?.musicCarouselShelfBasicHeaderRenderer?
                    .moreContentButton?.buttonRenderer?.navigationEndpoint?.browseEndpoint?.browseId == browseId
            }?.musicCarouselShelfRenderer
        }

        let albums = (shelf(forBrowseId: "FEmusic_new_releases_albums")?.contents ?? [])
            .compactMap(\.musicTwoRowItemRenderer)
            .compactMap { ItemParser.item(from: $0) }
            .compactMap { item -> AlbumItem? in
                if case .album(let album) = item { return album }
                return nil
            }

        let moods = (shelf(forBrowseId: "FEmusic_moods_and_genres")?.contents ?? [])
            .compactMap(\.musicNavigationButtonRenderer)
            .compactMap { renderer -> MoodAndGenre? in
                guard let title = renderer.buttonText?.text else { return nil }
                return MoodAndGenre(
                    title: title,
                    endpoint: renderer.clickCommand?.browseEndpoint,
                    stripeColor: renderer.solid?.leftStripeColor
                )
            }

        return ExplorePage(newReleaseAlbums: albums, moodAndGenres: moods)
    }

    public func browse(browseId: String, params: String? = nil) async throws -> BrowseResult {
        let response = try await api.browse(browseId: browseId, params: params)
        let page = HomePage.parse(response)
        return BrowseResult(
            title: response.header?.musicHeaderRenderer?.title?.text,
            sections: page.sections
        )
    }

    // MARK: - Search

    public struct SearchFilter: Sendable, Hashable {
        public let params: String
        public let title: String

        public static let songs = SearchFilter(params: "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D", title: "Songs")
        public static let videos = SearchFilter(params: "EgWKAQIQAWoKEAkQChAFEAMQBA%3D%3D", title: "Videos")
        public static let albums = SearchFilter(params: "EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D", title: "Alben")
        public static let artists = SearchFilter(params: "EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D", title: "Künstler")
        public static let featuredPlaylists = SearchFilter(
            params: "EgeKAQQoADgBagwQDhAKEAMQBRAJEAQ%3D", title: "Playlists")
        public static let communityPlaylists = SearchFilter(
            params: "EgeKAQQoAEABagoQAxAEEAoQCRAF", title: "Community")

        public static let all: [SearchFilter] = [
            .songs, .videos, .albums, .artists, .featuredPlaylists, .communityPlaylists,
        ]
    }

    public func search(query: String, filter: SearchFilter) async throws -> SearchResult {
        let response = try await api.search(query: query, params: filter.params)
        let shelf = response.contents?.tabbedSearchResultsRenderer?
            .sectionList()?.contents?.compactMap(\.musicShelfRenderer).first
        return SearchResult(
            items: (shelf?.items ?? []).compactMap { ItemParser.item(from: $0) },
            continuation: shelf?.continuationToken
        )
    }

    public func searchContinuation(_ continuation: String) async throws -> SearchResult {
        let response = try await api.search(continuation: continuation)
        let shelf = response.continuationContents?.musicShelfContinuation
        return SearchResult(
            items: (shelf?.items ?? []).compactMap { ItemParser.item(from: $0) },
            continuation: shelf?.continuationToken
        )
    }

    /// The unfiltered search page: several small shelves ("Top result",
    /// "Songs", "Albums", …) instead of one long list.
    public func searchSummary(query: String) async throws -> [SearchSummary] {
        let response = try await api.search(query: query)
        let contents = response.contents?.tabbedSearchResultsRenderer?.sectionList()?.contents ?? []
        return contents.compactMap { content -> SearchSummary? in
            guard let shelf = content.musicShelfRenderer, let title = shelf.title?.text else { return nil }
            let items = shelf.items.compactMap { ItemParser.item(from: $0) }
            return items.isEmpty ? nil : SearchSummary(title: title, items: items)
        }
    }

    public func searchSuggestions(query: String) async throws -> SearchSuggestions {
        let response = try await api.searchSuggestions(input: query)
        var queries: [String] = []
        var items: [YTItem] = []
        for section in response.contents ?? [] {
            for suggestion in section.searchSuggestionsSectionRenderer?.contents ?? [] {
                if let text = suggestion.searchSuggestionRenderer?.suggestion?.joined {
                    queries.append(text)
                } else if let renderer = suggestion.musicResponsiveListItemRenderer,
                          let item = ItemParser.item(from: renderer) {
                    items.append(item)
                }
            }
        }
        return SearchSuggestions(queries: queries, items: items)
    }

    // MARK: - Album / playlist / artist

    public func album(browseId: String) async throws -> AlbumPage {
        let response = try await api.browse(browseId: browseId)
        // YT Music serves album pages in either layout depending on the
        // rollout: a single column with a header section, or two columns with
        // the track list on the right.
        let singleColumn = response.contents?.singleColumnBrowseResultsRenderer?.sectionList()
        let twoColumn = response.contents?.twoColumnBrowseResultsRenderer
        let sections = singleColumn?.contents
            ?? twoColumn?.secondaryContents?.sectionListRenderer?.contents
            ?? []
        let headerSection = twoColumn?.tabs?.first?.tabRenderer?.content?
            .sectionListRenderer?.contents?.compactMap(\.musicResponsiveHeaderRenderer).first
            ?? sections.compactMap(\.musicResponsiveHeaderRenderer).first
            ?? response.header?.musicDetailHeaderRenderer

        let trackRenderers = sections.compactMap(\.musicShelfRenderer).first?.items
            ?? sections.compactMap(\.musicPlaylistShelfRenderer).first?.items
            ?? []

        let title = headerSection?.title?.text ?? "Album"
        let subtitleRuns = (headerSection?.subtitle?.runs ?? []).oddElements()
        let artists = subtitleRuns
            .filter { $0.navigationEndpoint?.browseEndpoint?.browseId?.hasPrefix("UC") == true }
            .map { ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId) }
        let year = subtitleRuns.compactMap { Int($0.text) }.last
        let thumbnail = headerSection?.thumbnail?.url

        let playlistId = headerSection?.buttons?
            .compactMap(\.buttonRenderer?.navigationEndpoint?.anyWatchEndpoint?.playlistId).first

        var album = AlbumItem(
            browseId: browseId,
            playlistId: playlistId,
            title: title,
            artists: artists.isEmpty ? nil : artists,
            year: year,
            thumbnail: thumbnail,
            explicit: false,
            description: headerSection?.description?.musicDescriptionShelfRenderer?.description?.joined
        )

        // Album tracks omit their own artwork and artist, inheriting the
        // album's — fill them in so rows and Now Playing look right.
        let songs: [SongItem] = trackRenderers.compactMap { renderer in
            guard var song = ItemParser.song(from: renderer) else { return nil }
            if song.thumbnail == nil { song.thumbnail = album.thumbnail }
            if song.artists.isEmpty { song.artists = album.artists ?? [] }
            if song.album == nil { song.album = AlbumRef(name: album.title, id: browseId) }
            return song
        }
        if album.playlistId == nil {
            album.playlistId = trackRenderers.first?.overlay?.playEndpoint?.anyWatchEndpoint?.playlistId
        }

        let otherVersions = sections.compactMap(\.musicCarouselShelfRenderer)
            .flatMap { $0.contents ?? [] }
            .compactMap(\.musicTwoRowItemRenderer)
            .compactMap { ItemParser.item(from: $0) }
            .compactMap { item -> AlbumItem? in
                if case .album(let other) = item, other.browseId != browseId { return other }
                return nil
            }

        return AlbumPage(album: album, songs: songs, otherVersions: otherVersions)
    }

    public func playlist(playlistId: String) async throws -> PlaylistPage {
        let browseId = playlistId.hasPrefix("VL") ? playlistId : "VL\(playlistId)"
        let response = try await api.browse(browseId: browseId, setLogin: true)
        let singleColumn = response.contents?.singleColumnBrowseResultsRenderer?.sectionList()
        let twoColumn = response.contents?.twoColumnBrowseResultsRenderer
        let sections = singleColumn?.contents
            ?? twoColumn?.secondaryContents?.sectionListRenderer?.contents
            ?? []
        let editable = sections.compactMap(\.musicEditablePlaylistDetailHeaderRenderer).first
        let header = editable?.header?.musicResponsiveHeaderRenderer
            ?? twoColumn?.tabs?.first?.tabRenderer?.content?.sectionListRenderer?.contents?
                .compactMap(\.musicResponsiveHeaderRenderer).first
            ?? sections.compactMap(\.musicResponsiveHeaderRenderer).first

        let shelf = sections.compactMap(\.musicPlaylistShelfRenderer).first
        let musicShelf = sections.compactMap(\.musicShelfRenderer).first
        let renderers = shelf?.items ?? musicShelf?.items ?? []

        let playlist = PlaylistItem(
            id: String(playlistId.trimmingPrefix("VL")),
            title: header?.title?.text ?? "Playlist",
            author: header?.straplineTextOne?.runs?.first.map {
                ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
            },
            songCountText: header?.secondSubtitle?.joined,
            thumbnail: header?.thumbnail?.url,
            isEditable: editable != nil
        )

        return PlaylistPage(
            playlist: playlist,
            songs: renderers.compactMap { ItemParser.song(from: $0) },
            songsContinuation: shelf?.continuationToken ?? musicShelf?.continuationToken,
            description: header?.description?.musicDescriptionShelfRenderer?.description?.joined
        )
    }

    public func playlistContinuation(_ continuation: String) async throws -> ([SongItem], String?) {
        let response = try await api.browse(continuation: continuation, setLogin: true)
        let shelf = response.continuationContents?.musicPlaylistShelfContinuation
        let musicShelf = response.continuationContents?.musicShelfContinuation
        let renderers = shelf?.items ?? musicShelf?.items ?? []
        return (
            renderers.compactMap { ItemParser.song(from: $0) },
            shelf?.continuationToken ?? musicShelf?.continuationToken
        )
    }

    public func artist(browseId: String) async throws -> ArtistPage {
        let response = try await api.browse(browseId: browseId)
        let header = response.header?.musicImmersiveHeaderRenderer
        let visual = response.header?.musicVisualHeaderRenderer
        let sectionList = response.contents?.singleColumnBrowseResultsRenderer?.sectionList()

        let artist = ArtistItem(
            id: browseId,
            title: header?.title?.text ?? visual?.title?.text ?? "Künstler",
            thumbnail: header?.thumbnail?.url
                ?? header?.foregroundThumbnail?.url
                ?? visual?.foregroundThumbnail?.url
                ?? visual?.thumbnail?.url,
            channelId: header?.subscriptionButton?.subscribeButtonRenderer?.channelId,
            playEndpoint: header?.playButton?.buttonRenderer?.navigationEndpoint?.anyWatchEndpoint,
            shuffleEndpoint: header?.playButton?.buttonRenderer?.navigationEndpoint?.anyWatchEndpoint,
            radioEndpoint: header?.startRadioButton?.buttonRenderer?.navigationEndpoint?.anyWatchEndpoint
        )

        let page = HomePage.parse(response)
        var sections = page.sections
        // Artist pages lead with a track list shelf rather than a carousel,
        // which `HomePage.parse` skips.
        if let shelf = sectionList?.contents?.compactMap(\.musicShelfRenderer).first {
            let items = shelf.items.compactMap { ItemParser.item(from: $0) }
            if !items.isEmpty {
                sections.insert(
                    HomePage.Section(
                        title: shelf.title?.text ?? "Songs",
                        label: nil,
                        thumbnail: nil,
                        endpoint: shelf.bottomEndpoint?.browseEndpoint,
                        items: items
                    ),
                    at: 0
                )
            }
        }

        return ArtistPage(
            artist: artist,
            sections: sections,
            description: header?.description?.joined,
            subscribers: header?.subscriptionButton?.subscribeButtonRenderer?.subscriberCountText?.text,
            isSubscribed: header?.subscriptionButton?.subscribeButtonRenderer?.subscribed ?? false
        )
    }

    // MARK: - Library (requires login)

    public enum LibraryTab: String, Sendable, CaseIterable {
        case playlists = "FEmusic_liked_playlists"
        case songs = "FEmusic_liked_videos"
        case albums = "FEmusic_liked_albums"
        case artists = "FEmusic_library_corpus_track_artists"
        case history = "FEmusic_history"

        public var title: String {
            switch self {
            case .playlists: "Playlists"
            case .songs: "Songs"
            case .albums: "Alben"
            case .artists: "Künstler"
            case .history: "Verlauf"
            }
        }
    }

    public func library(_ tab: LibraryTab) async throws -> LibraryPage {
        // Liked songs live in the auto-playlist "LM" rather than a library
        // browse id, and come back as a playlist page.
        if tab == .songs {
            let page = try await playlist(playlistId: "LM")
            return LibraryPage(
                items: page.songs.map(YTItem.song),
                continuation: page.songsContinuation
            )
        }
        let response = try await api.browse(browseId: tab.rawValue, setLogin: true)
        return Self.libraryPage(from: response.contents?.singleColumnBrowseResultsRenderer?
            .sectionList()?.contents?.first)
    }

    public func libraryContinuation(_ continuation: String) async throws -> LibraryPage {
        let response = try await api.browse(continuation: continuation, setLogin: true)
        if let grid = response.continuationContents?.gridContinuation {
            return LibraryPage(
                items: (grid.items ?? []).compactMap(\.musicTwoRowItemRenderer)
                    .compactMap { ItemParser.item(from: $0) },
                continuation: grid.continuations?.token
            )
        }
        let shelf = response.continuationContents?.musicShelfContinuation
        return LibraryPage(
            items: (shelf?.items ?? []).compactMap { ItemParser.item(from: $0) },
            continuation: shelf?.continuationToken
        )
    }

    private static func libraryPage(from content: SectionListRenderer.Content?) -> LibraryPage {
        if let grid = content?.gridRenderer {
            return LibraryPage(
                items: (grid.items ?? []).compactMap(\.musicTwoRowItemRenderer)
                    .compactMap { ItemParser.item(from: $0) },
                continuation: grid.continuations?.token
            )
        }
        let shelf = content?.musicShelfRenderer
        return LibraryPage(
            items: (shelf?.items ?? []).compactMap { ItemParser.item(from: $0) },
            continuation: shelf?.continuationToken
        )
    }

    // MARK: - Queue / radio

    public func next(endpoint: WatchEndpoint, continuation: String? = nil) async throws -> NextResult {
        let response = try await api.next(
            videoId: endpoint.videoId,
            playlistId: endpoint.playlistId,
            playlistSetVideoId: endpoint.playlistSetVideoId,
            index: endpoint.index,
            params: endpoint.params,
            continuation: continuation
        )

        let panel: PlaylistPanelRenderer?
        if let continuationPanel = response.continuationContents?.playlistPanelContinuation {
            panel = continuationPanel
        } else {
            panel = response.contents?.singleColumnMusicWatchNextResultsRenderer?
                .tabbedRenderer?.watchNextTabbedResultsRenderer?
                .tabs?.first?.tabRenderer?.content?.musicQueueRenderer?.content?.playlistPanelRenderer
        }

        let contents = panel?.contents ?? []
        let songs = contents.compactMap(\.playlistPanelVideoRenderer)
            .compactMap { ItemParser.song(from: $0) }
        let currentIndex = contents.compactMap(\.playlistPanelVideoRenderer)
            .firstIndex { $0.selected == true }
        let automix = contents.compactMap(\.automixPreviewVideoRenderer).first?
            .content?.automixPlaylistVideoRenderer?.navigationEndpoint?.anyWatchEndpoint

        return NextResult(
            title: panel?.title,
            items: songs,
            currentIndex: currentIndex,
            playlistId: panel?.playlistId ?? endpoint.playlistId,
            continuation: panel?.continuations?.token,
            endpoint: response.currentVideoEndpoint?.watchEndpoint ?? endpoint,
            automixEndpoint: automix
        )
    }

    /// Fills a queue from a playlist id without playing anything yet.
    public func queue(videoIds: [String]? = nil, playlistId: String? = nil) async throws -> [SongItem] {
        let response = try await api.getQueue(videoIds: videoIds, playlistId: playlistId)
        return (response.queueDatas ?? [])
            .compactMap(\.content?.playlistPanelVideoRenderer)
            .compactMap { ItemParser.song(from: $0) }
    }

    // MARK: - Playback

    /// Resolves a directly playable audio URL, trying each client in
    /// `YouTubeClient.playbackChain` until one yields an unsigned stream.
    public func playbackStream(videoId: String, playlistId: String? = nil) async throws -> PlaybackStream {
        if let cached = streamCache[videoId], !cached.isExpired {
            return cached
        }
        streamCache = streamCache.filter { !$0.value.isExpired }

        var lastReason: String?
        for client in YouTubeClient.playbackChain {
            do {
                let response = try await api.player(
                    client: client,
                    videoId: videoId,
                    playlistId: playlistId
                )
                guard response.playabilityStatus?.isPlayable == true else {
                    lastReason = response.playabilityStatus?.reason
                        ?? response.playabilityStatus?.status
                    log.info("Client \(client.clientName) refused \(videoId): \(lastReason ?? "unknown")")
                    continue
                }
                guard let format = response.streamingData?.bestAudioFormat,
                      let urlString = format.url,
                      let url = URL(string: urlString)
                else {
                    lastReason = "Kein direkter Stream"
                    continue
                }
                let expiresIn = response.streamingData?.expiresInSeconds.flatMap(Double.init) ?? 21_540
                let stream = PlaybackStream(
                    videoId: videoId,
                    url: url,
                    mimeType: format.mimeType,
                    bitrate: format.bitrate,
                    duration: response.videoDetails?.duration
                        ?? format.approxDurationMs.flatMap { Int($0).map { $0 / 1000 } },
                    loudnessDb: format.loudnessDb
                        ?? response.playerConfig?.audioConfig?.loudnessDb,
                    // Renew a little early so a track never dies mid-playback.
                    expiresAt: Date().addingTimeInterval(expiresIn - 60),
                    userAgent: client.userAgent,
                    playbackTrackingURL: response.playbackTracking?.videostatsPlaybackUrl?.baseUrl
                )
                streamCache[videoId] = stream
                return stream
            } catch {
                lastReason = error.localizedDescription
                log.error("player(\(client.clientName)) failed for \(videoId): \(error.localizedDescription)")
            }
        }
        throw InnerTubeError.notPlayable(reason: lastReason)
    }

    public func registerPlayback(stream: PlaybackStream, playlistId: String?) async {
        guard let url = stream.playbackTrackingURL else { return }
        // A 16-character client playback nonce, as the web player generates.
        let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
        let cpn = String((0..<16).compactMap { _ in alphabet.randomElement() })
        do {
            try await api.registerPlayback(url: url, cpn: cpn, playlistId: playlistId)
        } catch {
            // History reporting is best-effort; playback already works.
            log.debug("registerPlayback failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Lyrics

    /// Lyrics hang off the watch page's "Lyrics" tab, which is a browse
    /// endpoint that has to be discovered per track.
    public func lyrics(videoId: String) async throws -> String? {
        let response = try await api.next(
            videoId: videoId,
            playlistId: nil,
            playlistSetVideoId: nil,
            index: nil,
            params: nil
        )
        let tabs = response.contents?.singleColumnMusicWatchNextResultsRenderer?
            .tabbedRenderer?.watchNextTabbedResultsRenderer?.tabs ?? []
        guard let browseId = tabs
            .compactMap(\.tabRenderer?.endpoint?.browseEndpoint)
            .first(where: { $0.pageType == "MUSIC_PAGE_TYPE_TRACK_LYRICS" })?
            .browseId
        else { return nil }

        let lyricsResponse = try await api.browse(browseId: browseId)
        return lyricsResponse.contents?.sectionListRenderer?.contents?
            .compactMap(\.musicDescriptionShelfRenderer?.description?.joined).first
    }

    // MARK: - Mutations

    public func setLiked(videoId: String, liked: Bool) async throws {
        _ = try await api.mutate(
            path: liked ? "like/like" : "like/removelike",
            body: LikeBody(
                context: await api.context(for: .webRemix, authenticated: true),
                target: LikeBody.Target(videoId: videoId, playlistId: nil)
            )
        )
    }

    public func setPlaylistLiked(playlistId: String, liked: Bool) async throws {
        _ = try await api.mutate(
            path: liked ? "like/like" : "like/removelike",
            body: LikeBody(
                context: await api.context(for: .webRemix, authenticated: true),
                target: LikeBody.Target(videoId: nil, playlistId: playlistId)
            )
        )
    }

    /// Library add/remove is a feedback token the shelf handed us, not an id.
    public func sendLibraryToken(_ token: String) async throws {
        _ = try await api.feedback(tokens: [token])
    }

    public func addToPlaylist(playlistId: String, videoId: String) async throws {
        _ = try await api.mutate(
            path: "browse/edit_playlist",
            body: EditPlaylistBody(
                context: await api.context(for: .webRemix, authenticated: true),
                playlistId: String(playlistId.trimmingPrefix("VL")),
                actions: [.add(videoId: videoId)]
            )
        )
    }

    public func removeFromPlaylist(playlistId: String, videoId: String, setVideoId: String) async throws {
        _ = try await api.mutate(
            path: "browse/edit_playlist",
            body: EditPlaylistBody(
                context: await api.context(for: .webRemix, authenticated: true),
                playlistId: String(playlistId.trimmingPrefix("VL")),
                actions: [.remove(videoId: videoId, setVideoId: setVideoId)]
            )
        )
    }

    public func createPlaylist(title: String) async throws -> String? {
        let data = try await api.mutate(
            path: "playlist/create",
            body: CreatePlaylistBody(
                context: await api.context(for: .webRemix, authenticated: true),
                title: title
            )
        )
        struct CreatePlaylistResponse: Decodable { var playlistId: String? }
        return try? JSONDecoder().decode(CreatePlaylistResponse.self, from: data).playlistId
    }

    public func deletePlaylist(playlistId: String) async throws {
        _ = try await api.mutate(
            path: "playlist/delete",
            body: DeletePlaylistBody(
                context: await api.context(for: .webRemix, authenticated: true),
                playlistId: String(playlistId.trimmingPrefix("VL"))
            )
        )
    }

    public func renamePlaylist(playlistId: String, name: String) async throws {
        _ = try await api.mutate(
            path: "browse/edit_playlist",
            body: EditPlaylistBody(
                context: await api.context(for: .webRemix, authenticated: true),
                playlistId: String(playlistId.trimmingPrefix("VL")),
                actions: [.rename(name)]
            )
        )
    }
}
