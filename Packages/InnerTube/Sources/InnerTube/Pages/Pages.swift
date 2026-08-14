import Foundation

// Page-shaped results. Each one mirrors a Convx `innertube/pages/*.kt` type:
// the parsing lives here so `YouTube` only has to make the request and hand the
// response over.

public struct HomePage: Sendable, Hashable {
    public struct Chip: Sendable, Hashable, Identifiable {
        public var title: String
        public var endpoint: BrowseEndpoint?
        public var deselectEndpoint: BrowseEndpoint?

        public var id: String { title }
    }

    public struct Section: Sendable, Hashable, Identifiable {
        public var title: String
        public var label: String?
        public var thumbnail: String?
        public var endpoint: BrowseEndpoint?
        public var items: [YTItem]

        public var id: String { "\(title)-\(items.first?.id ?? "")" }

        /// Public so the app can build shelves of its own (an album's "other
        /// versions", say) and reuse the same carousel view.
        public init(
            title: String,
            label: String? = nil,
            thumbnail: String? = nil,
            endpoint: BrowseEndpoint? = nil,
            items: [YTItem]
        ) {
            self.title = title
            self.label = label
            self.thumbnail = thumbnail
            self.endpoint = endpoint
            self.items = items
        }
    }

    public var chips: [Chip]
    public var sections: [Section]
    public var continuation: String?

    static func parse(_ response: BrowseResponse) -> HomePage {
        let sectionList = response.contents?.singleColumnBrowseResultsRenderer?.sectionList()
        let chips = (sectionList?.header?.chipCloudRenderer?.chips ?? []).compactMap { chip -> Chip? in
            guard let renderer = chip.chipCloudChipRenderer, let title = renderer.text?.text else { return nil }
            return Chip(
                title: title,
                endpoint: renderer.navigationEndpoint?.browseEndpoint,
                deselectEndpoint: renderer.onDeselectedCommand?.browseEndpoint
            )
        }
        return HomePage(
            chips: chips,
            sections: sections(from: sectionList?.contents ?? []),
            continuation: sectionList?.continuations?.token
        )
    }

    static func parseContinuation(_ response: BrowseResponse) -> HomePage {
        let sectionList = response.continuationContents?.sectionListContinuation
        let appended = response.onResponseReceivedActions?
            .compactMap(\.appendContinuationItemsAction?.continuationItems).flatMap { $0 }
        return HomePage(
            chips: [],
            sections: sections(from: sectionList?.contents ?? appended ?? []),
            continuation: sectionList?.continuations?.token
        )
    }

    private static func sections(from contents: [SectionListRenderer.Content]) -> [Section] {
        contents.compactMap { content -> Section? in
            guard let shelf = content.musicCarouselShelfRenderer,
                  let header = shelf.header?.musicCarouselShelfBasicHeaderRenderer,
                  let title = header.title?.text
            else { return nil }
            let items = (shelf.contents ?? []).compactMap { item -> YTItem? in
                if let card = item.musicTwoRowItemRenderer { return ItemParser.item(from: card) }
                if let row = item.musicResponsiveListItemRenderer { return ItemParser.item(from: row) }
                return nil
            }
            guard !items.isEmpty else { return nil }
            return Section(
                title: title,
                label: header.strapline?.text,
                thumbnail: header.thumbnail?.url,
                endpoint: header.moreContentButton?.buttonRenderer?.navigationEndpoint?.browseEndpoint,
                items: items
            )
        }
    }
}

public struct SearchResult: Sendable, Hashable {
    public var items: [YTItem]
    public var continuation: String?
}

public struct SearchSummary: Sendable, Hashable, Identifiable {
    public var title: String
    public var items: [YTItem]

    public var id: String { title }
}

public struct AlbumPage: Sendable, Hashable {
    public var album: AlbumItem
    public var songs: [SongItem]
    public var otherVersions: [AlbumItem]

    public var duration: Int? {
        let durations = songs.compactMap(\.duration)
        return durations.isEmpty ? nil : durations.reduce(0, +)
    }
}

public struct PlaylistPage: Sendable, Hashable {
    public var playlist: PlaylistItem
    public var songs: [SongItem]
    public var songsContinuation: String?
    public var description: String?
}

public struct ArtistPage: Sendable, Hashable {
    public var artist: ArtistItem
    public var sections: [HomePage.Section]
    public var description: String?
    public var subscribers: String?
    public var isSubscribed: Bool
}

public struct LibraryPage: Sendable, Hashable {
    public var items: [YTItem]
    public var continuation: String?
}

public struct ExplorePage: Sendable, Hashable {
    public var newReleaseAlbums: [AlbumItem]
    public var moodAndGenres: [MoodAndGenre]
}

public struct MoodAndGenre: Sendable, Hashable, Identifiable {
    public var title: String
    public var endpoint: BrowseEndpoint?
    public var stripeColor: Int?

    public var id: String { title }
}

public struct BrowseResult: Sendable, Hashable {
    public var title: String?
    public var sections: [HomePage.Section]
}

/// Result of a `next` call: the queue built around a track, plus what to ask
/// for to grow it.
public struct NextResult: Sendable, Hashable {
    public var title: String?
    public var items: [SongItem]
    public var currentIndex: Int?
    public var playlistId: String?
    public var continuation: String?
    public var endpoint: WatchEndpoint?
    /// Endpoint that turns a finished queue into an endless radio.
    public var automixEndpoint: WatchEndpoint?
}

public struct SearchSuggestions: Sendable, Hashable {
    public var queries: [String]
    public var items: [YTItem]
}
