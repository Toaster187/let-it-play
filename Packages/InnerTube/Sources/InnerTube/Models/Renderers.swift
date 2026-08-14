import Foundation

// Response models for the renderer tree InnerTube returns. Ported from Convx
// `innertube/models/`. Every field is optional on purpose: YouTube adds,
// renames and drops renderers without warning, and a single missing key must
// never fail a whole page — the parsers in Pages/ decide what is essential.

// MARK: - Text

public struct Runs: Codable, Sendable, Hashable {
    public var runs: [Run]?

    public var text: String? { runs?.first?.text }
    public var joined: String? {
        guard let runs, !runs.isEmpty else { return nil }
        return runs.map(\.text).joined()
    }
}

public struct Run: Codable, Sendable, Hashable {
    public var text: String
    public var navigationEndpoint: NavigationEndpoint?
}

// MARK: - Thumbnails

public struct Thumbnail: Codable, Sendable, Hashable {
    public var url: String
    public var width: Int?
    public var height: Int?
}

public struct Thumbnails: Codable, Sendable, Hashable {
    public var thumbnails: [Thumbnail]?

    /// The last entry is the largest. YouTube also accepts a resized variant of
    /// most artwork URLs — see `ImageURL.resized`.
    public var best: String? { thumbnails?.last?.url }
}

public struct ThumbnailRenderer: Codable, Sendable, Hashable {
    public var musicThumbnailRenderer: MusicThumbnailRenderer?
    public var musicAnimatedThumbnailRenderer: MusicAnimatedThumbnailRenderer?

    public struct MusicThumbnailRenderer: Codable, Sendable, Hashable {
        public var thumbnail: Thumbnails?
        public var thumbnailCrop: String?
        public var thumbnailScale: String?

        public var url: String? { thumbnail?.best }
    }

    public struct MusicAnimatedThumbnailRenderer: Codable, Sendable, Hashable {
        public var animatedThumbnail: Thumbnails?
        public var backupRenderer: MusicThumbnailRenderer?
    }

    public var url: String? {
        musicThumbnailRenderer?.url ?? musicAnimatedThumbnailRenderer?.backupRenderer?.url
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        musicThumbnailRenderer = try container.decodeFirst(
            MusicThumbnailRenderer.self,
            keys: ["musicThumbnailRenderer", "croppedSquareThumbnailRenderer"]
        )
        musicAnimatedThumbnailRenderer = try container.decodeFirst(
            MusicAnimatedThumbnailRenderer.self,
            keys: ["musicAnimatedThumbnailRenderer"]
        )
    }
}

// MARK: - Endpoints

public struct NavigationEndpoint: Codable, Sendable, Hashable {
    public var watchEndpoint: WatchEndpoint?
    public var watchPlaylistEndpoint: WatchEndpoint?
    public var browseEndpoint: BrowseEndpoint?
    public var searchEndpoint: SearchEndpoint?
    public var continuationCommand: ContinuationCommand?

    public struct ContinuationCommand: Codable, Sendable, Hashable {
        public var token: String?
    }

    public var anyWatchEndpoint: WatchEndpoint? { watchEndpoint ?? watchPlaylistEndpoint }

    public var musicVideoType: String? {
        anyWatchEndpoint?.watchEndpointMusicSupportedConfigs?.watchEndpointMusicConfig?.musicVideoType
    }
}

public struct WatchEndpoint: Codable, Sendable, Hashable {
    public var videoId: String?
    public var playlistId: String?
    public var playlistSetVideoId: String?
    public var params: String?
    public var index: Int?
    public var watchEndpointMusicSupportedConfigs: WatchEndpointMusicSupportedConfigs?

    public init(
        videoId: String? = nil,
        playlistId: String? = nil,
        playlistSetVideoId: String? = nil,
        params: String? = nil,
        index: Int? = nil,
        watchEndpointMusicSupportedConfigs: WatchEndpointMusicSupportedConfigs? = nil
    ) {
        self.videoId = videoId
        self.playlistId = playlistId
        self.playlistSetVideoId = playlistSetVideoId
        self.params = params
        self.index = index
        self.watchEndpointMusicSupportedConfigs = watchEndpointMusicSupportedConfigs
    }

    public struct WatchEndpointMusicSupportedConfigs: Codable, Sendable, Hashable {
        public var watchEndpointMusicConfig: WatchEndpointMusicConfig?

        public struct WatchEndpointMusicConfig: Codable, Sendable, Hashable {
            public var musicVideoType: String?
        }
    }

    /// Audio track ("Album Track Video") as opposed to an actual music video.
    public static let musicVideoTypeATV = "MUSIC_VIDEO_TYPE_ATV"
}

public struct BrowseEndpoint: Codable, Sendable, Hashable {
    public var browseId: String?
    public var params: String?
    public var browseEndpointContextSupportedConfigs: SupportedConfigs?

    public init(browseId: String?, params: String? = nil) {
        self.browseId = browseId
        self.params = params
        self.browseEndpointContextSupportedConfigs = nil
    }

    public struct SupportedConfigs: Codable, Sendable, Hashable {
        public var browseEndpointContextMusicConfig: MusicConfig?

        public struct MusicConfig: Codable, Sendable, Hashable {
            public var pageType: String?
        }
    }

    public var pageType: String? {
        browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig?.pageType
    }

    public var isArtistEndpoint: Bool {
        pageType == PageType.artist || pageType == PageType.libraryArtist
    }
    public var isAlbumEndpoint: Bool {
        pageType == PageType.album || pageType == PageType.audiobook
    }
    public var isPlaylistEndpoint: Bool { pageType == PageType.playlist }

    public enum PageType {
        public static let album = "MUSIC_PAGE_TYPE_ALBUM"
        public static let audiobook = "MUSIC_PAGE_TYPE_AUDIOBOOK"
        public static let playlist = "MUSIC_PAGE_TYPE_PLAYLIST"
        public static let artist = "MUSIC_PAGE_TYPE_ARTIST"
        public static let libraryArtist = "MUSIC_PAGE_TYPE_LIBRARY_ARTIST"
        public static let userChannel = "MUSIC_PAGE_TYPE_USER_CHANNEL"
    }
}

public struct SearchEndpoint: Codable, Sendable, Hashable {
    public var query: String?
    public var params: String?
}

// MARK: - Badges / menus

public struct Badges: Codable, Sendable, Hashable {
    public var musicInlineBadgeRenderer: MusicInlineBadgeRenderer?

    public struct MusicInlineBadgeRenderer: Codable, Sendable, Hashable {
        public var icon: Icon?
    }

    public var isExplicit: Bool {
        musicInlineBadgeRenderer?.icon?.iconType == "MUSIC_EXPLICIT_BADGE"
    }
}

public struct Icon: Codable, Sendable, Hashable {
    public var iconType: String?
}

public struct Menu: Codable, Sendable, Hashable {
    public var menuRenderer: MenuRenderer?

    public struct MenuRenderer: Codable, Sendable, Hashable {
        public var items: [Item]?

        public struct Item: Codable, Sendable, Hashable {
            public var menuNavigationItemRenderer: MenuNavigationItemRenderer?
            public var toggleMenuServiceItemRenderer: ToggleMenuServiceItemRenderer?

            public struct MenuNavigationItemRenderer: Codable, Sendable, Hashable {
                public var text: Runs?
                public var icon: Icon?
                public var navigationEndpoint: NavigationEndpoint?
            }

            public struct ToggleMenuServiceItemRenderer: Codable, Sendable, Hashable {
                public var defaultIcon: Icon?
                public var defaultServiceEndpoint: ServiceEndpoint?
                public var toggledServiceEndpoint: ServiceEndpoint?

                public struct ServiceEndpoint: Codable, Sendable, Hashable {
                    public var feedbackEndpoint: FeedbackEndpoint?

                    public struct FeedbackEndpoint: Codable, Sendable, Hashable {
                        public var feedbackToken: String?
                    }
                }
            }
        }
    }

    func endpoint(iconType: String) -> NavigationEndpoint? {
        menuRenderer?.items?
            .first { $0.menuNavigationItemRenderer?.icon?.iconType == iconType }?
            .menuNavigationItemRenderer?.navigationEndpoint
    }

    /// "Add to library" / "Remove from library" ride on the same toggle item;
    /// which side is which is decided by the default icon.
    var libraryTokens: (add: String?, remove: String?) {
        var add: String?
        var remove: String?
        for item in menuRenderer?.items ?? [] {
            guard let toggle = item.toggleMenuServiceItemRenderer,
                  let defaultToken = toggle.defaultServiceEndpoint?.feedbackEndpoint?.feedbackToken
            else { continue }
            let toggledToken = toggle.toggledServiceEndpoint?.feedbackEndpoint?.feedbackToken
            switch toggle.defaultIcon?.iconType {
            case "LIBRARY_ADD":
                add = defaultToken
                remove = remove ?? toggledToken
            case "LIBRARY_REMOVE", "LIBRARY_SAVED":
                remove = defaultToken
                add = add ?? toggledToken
            default:
                continue
            }
        }
        return (add, remove)
    }
}

// MARK: - Continuations

public struct Continuation: Codable, Sendable, Hashable {
    public var nextContinuationData: NextContinuationData?

    public struct NextContinuationData: Codable, Sendable, Hashable {
        public var continuation: String?
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        nextContinuationData = try container.decodeFirst(
            NextContinuationData.self,
            keys: ["nextContinuationData", "nextRadioContinuationData"]
        )
    }
}

extension Array where Element == Continuation {
    public var token: String? { first?.nextContinuationData?.continuation }
}

public struct ContinuationItemRenderer: Codable, Sendable, Hashable {
    public var continuationEndpoint: NavigationEndpoint?
}

// MARK: - Item renderers

/// A row: thumbnail, title column, then one or more subtitle columns.
/// Search results, playlist tracks and library lists are all built from this.
public struct MusicResponsiveListItemRenderer: Codable, Sendable, Hashable {
    public var badges: [Badges]?
    public var fixedColumns: [FlexColumn]?
    public var flexColumns: [FlexColumn]?
    public var thumbnail: ThumbnailRenderer?
    public var menu: Menu?
    public var playlistItemData: PlaylistItemData?
    public var overlay: Overlay?
    public var navigationEndpoint: NavigationEndpoint?

    public struct FlexColumn: Codable, Sendable, Hashable {
        public var renderer: Renderer?

        public struct Renderer: Codable, Sendable, Hashable {
            public var text: Runs?
        }

        public var runs: [Run]? { renderer?.text?.runs }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: AnyCodingKey.self)
            renderer = try container.decodeFirst(
                Renderer.self,
                keys: [
                    "musicResponsiveListItemFlexColumnRenderer",
                    "musicResponsiveListItemFixedColumnRenderer",
                ]
            )
        }
    }

    public struct PlaylistItemData: Codable, Sendable, Hashable {
        public var playlistSetVideoId: String?
        public var videoId: String?
    }

    public struct Overlay: Codable, Sendable, Hashable {
        public var musicItemThumbnailOverlayRenderer: OverlayRenderer?

        public struct OverlayRenderer: Codable, Sendable, Hashable {
            public var content: Content?

            public struct Content: Codable, Sendable, Hashable {
                public var musicPlayButtonRenderer: PlayButtonRenderer?

                public struct PlayButtonRenderer: Codable, Sendable, Hashable {
                    public var playNavigationEndpoint: NavigationEndpoint?
                }
            }
        }

        public var playEndpoint: NavigationEndpoint? {
            musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer?.playNavigationEndpoint
        }
    }

    /// A row with no navigation endpoint is a track; anything else declares
    /// what kind of page it opens.
    public var isSong: Bool {
        navigationEndpoint == nil
            || navigationEndpoint?.watchEndpoint != nil
            || navigationEndpoint?.watchPlaylistEndpoint != nil
    }
    public var isAlbum: Bool { navigationEndpoint?.browseEndpoint?.isAlbumEndpoint == true }
    public var isArtist: Bool { navigationEndpoint?.browseEndpoint?.isArtistEndpoint == true }
    public var isPlaylist: Bool { navigationEndpoint?.browseEndpoint?.isPlaylistEndpoint == true }

    public var videoId: String? {
        playlistItemData?.videoId
            ?? navigationEndpoint?.watchEndpoint?.videoId
            ?? overlay?.playEndpoint?.watchEndpoint?.videoId
    }

    public var musicVideoType: String? {
        overlay?.playEndpoint?.musicVideoType ?? navigationEndpoint?.musicVideoType
    }

    public var isExplicit: Bool { badges?.contains { $0.isExplicit } == true }

    public func column(_ index: Int) -> [Run]? {
        guard let flexColumns, flexColumns.indices.contains(index) else { return nil }
        return flexColumns[index].runs
    }
}

/// A card: large artwork over a title and subtitle. Home-feed carousels and
/// grids are built from this.
public struct MusicTwoRowItemRenderer: Codable, Sendable, Hashable {
    public var title: Runs?
    public var subtitle: Runs?
    public var subtitleBadges: [Badges]?
    public var menu: Menu?
    public var thumbnailRenderer: ThumbnailRenderer?
    public var navigationEndpoint: NavigationEndpoint?
    public var thumbnailOverlay: MusicResponsiveListItemRenderer.Overlay?

    public var isSong: Bool { navigationEndpoint?.watchEndpoint != nil }
    public var isAlbum: Bool { navigationEndpoint?.browseEndpoint?.isAlbumEndpoint == true }
    public var isArtist: Bool { navigationEndpoint?.browseEndpoint?.isArtistEndpoint == true }
    public var isPlaylist: Bool { navigationEndpoint?.browseEndpoint?.isPlaylistEndpoint == true }

    public var isExplicit: Bool { subtitleBadges?.contains { $0.isExplicit } == true }

    public var musicVideoType: String? {
        thumbnailOverlay?.playEndpoint?.musicVideoType ?? navigationEndpoint?.musicVideoType
    }
}

public struct MusicNavigationButtonRenderer: Codable, Sendable, Hashable {
    public var buttonText: Runs?
    public var solid: Solid?
    public var clickCommand: NavigationEndpoint?

    public struct Solid: Codable, Sendable, Hashable {
        public var leftStripeColor: Int?
    }
}

// MARK: - Shelves

public struct MusicCarouselShelfRenderer: Codable, Sendable, Hashable {
    public var header: Header?
    public var contents: [Content]?

    public struct Header: Codable, Sendable, Hashable {
        public var musicCarouselShelfBasicHeaderRenderer: BasicHeaderRenderer?

        public struct BasicHeaderRenderer: Codable, Sendable, Hashable {
            public var strapline: Runs?
            public var title: Runs?
            public var thumbnail: ThumbnailRenderer?
            public var moreContentButton: Button?
        }
    }

    public struct Content: Codable, Sendable, Hashable {
        public var musicTwoRowItemRenderer: MusicTwoRowItemRenderer?
        public var musicResponsiveListItemRenderer: MusicResponsiveListItemRenderer?
        public var musicNavigationButtonRenderer: MusicNavigationButtonRenderer?
    }
}

public struct Button: Codable, Sendable, Hashable {
    public var buttonRenderer: ButtonRenderer?

    public struct ButtonRenderer: Codable, Sendable, Hashable {
        public var text: Runs?
        public var icon: Icon?
        public var navigationEndpoint: NavigationEndpoint?
    }
}

public struct MusicShelfRenderer: Codable, Sendable, Hashable {
    public var title: Runs?
    public var contents: [Content]?
    public var continuations: [Continuation]?
    public var bottomEndpoint: NavigationEndpoint?
    public var moreContentButton: Button?

    public struct Content: Codable, Sendable, Hashable {
        public var musicResponsiveListItemRenderer: MusicResponsiveListItemRenderer?
        public var continuationItemRenderer: ContinuationItemRenderer?
    }

    public var items: [MusicResponsiveListItemRenderer] {
        contents?.compactMap(\.musicResponsiveListItemRenderer) ?? []
    }

    /// Newer responses carry the token inline in the last item instead of in a
    /// `continuations` array.
    public var continuationToken: String? {
        continuations?.token
            ?? contents?.compactMap(\.continuationItemRenderer).first?
                .continuationEndpoint?.continuationCommand?.token
    }
}

public struct MusicPlaylistShelfRenderer: Codable, Sendable, Hashable {
    public var playlistId: String?
    public var contents: [MusicShelfRenderer.Content]?
    public var continuations: [Continuation]?
    public var collapsedItemCount: Int?

    public var items: [MusicResponsiveListItemRenderer] {
        contents?.compactMap(\.musicResponsiveListItemRenderer) ?? []
    }

    public var continuationToken: String? {
        continuations?.token
            ?? contents?.compactMap(\.continuationItemRenderer).first?
                .continuationEndpoint?.continuationCommand?.token
    }
}

public struct GridRenderer: Codable, Sendable, Hashable {
    public var header: Header?
    public var items: [Item]?
    public var continuations: [Continuation]?

    public struct Header: Codable, Sendable, Hashable {
        public var gridHeaderRenderer: GridHeaderRenderer?

        public struct GridHeaderRenderer: Codable, Sendable, Hashable {
            public var title: Runs?
        }
    }

    public struct Item: Codable, Sendable, Hashable {
        public var musicTwoRowItemRenderer: MusicTwoRowItemRenderer?
        public var musicNavigationButtonRenderer: MusicNavigationButtonRenderer?
    }
}

public struct MusicDescriptionShelfRenderer: Codable, Sendable, Hashable {
    public var header: Runs?
    public var description: Runs?
}

/// Header of an album or playlist page in the current two-column layout.
public struct MusicResponsiveHeaderRenderer: Codable, Sendable, Hashable {
    public var thumbnail: ThumbnailRenderer?
    public var title: Runs?
    public var straplineTextOne: Runs?
    public var straplineThumbnail: ThumbnailRenderer?
    public var subtitle: Runs?
    public var secondSubtitle: Runs?
    public var description: Description?
    public var buttons: [Button]?
    public var facepile: Facepile?

    public struct Description: Codable, Sendable, Hashable {
        public var musicDescriptionShelfRenderer: MusicDescriptionShelfRenderer?
    }

    public struct Facepile: Codable, Sendable, Hashable {
        public var avatarStackViewModel: AvatarStackViewModel?

        public struct AvatarStackViewModel: Codable, Sendable, Hashable {
            public var text: TextModel?

            public struct TextModel: Codable, Sendable, Hashable {
                public var content: String?
            }
        }
    }
}

public struct MusicEditablePlaylistDetailHeaderRenderer: Codable, Sendable, Hashable {
    public var header: Header?
    public var editHeader: EditHeader?

    public struct Header: Codable, Sendable, Hashable {
        public var musicResponsiveHeaderRenderer: MusicResponsiveHeaderRenderer?
    }

    public struct EditHeader: Codable, Sendable, Hashable {
        public var musicPlaylistEditHeaderRenderer: EditHeaderRenderer?

        public struct EditHeaderRenderer: Codable, Sendable, Hashable {
            public var playlistId: String?
        }
    }
}

// MARK: - Section list / tabs

public struct SectionListRenderer: Codable, Sendable, Hashable {
    public var header: Header?
    public var contents: [Content]?
    public var continuations: [Continuation]?

    public struct Header: Codable, Sendable, Hashable {
        public var chipCloudRenderer: ChipCloudRenderer?

        public struct ChipCloudRenderer: Codable, Sendable, Hashable {
            public var chips: [Chip]?

            public struct Chip: Codable, Sendable, Hashable {
                public var chipCloudChipRenderer: ChipCloudChipRenderer?

                public struct ChipCloudChipRenderer: Codable, Sendable, Hashable {
                    public var isSelected: Bool?
                    public var navigationEndpoint: NavigationEndpoint?
                    public var onDeselectedCommand: NavigationEndpoint?
                    public var text: Runs?
                    public var uniqueId: String?
                }
            }
        }
    }

    public struct Content: Codable, Sendable, Hashable {
        public var musicCarouselShelfRenderer: MusicCarouselShelfRenderer?
        public var musicShelfRenderer: MusicShelfRenderer?
        public var musicPlaylistShelfRenderer: MusicPlaylistShelfRenderer?
        public var musicDescriptionShelfRenderer: MusicDescriptionShelfRenderer?
        public var musicResponsiveHeaderRenderer: MusicResponsiveHeaderRenderer?
        public var musicEditablePlaylistDetailHeaderRenderer: MusicEditablePlaylistDetailHeaderRenderer?
        public var gridRenderer: GridRenderer?
        public var itemSectionRenderer: ItemSectionRenderer?

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: AnyCodingKey.self)
            musicCarouselShelfRenderer = try container.decodeFirst(
                MusicCarouselShelfRenderer.self,
                keys: ["musicCarouselShelfRenderer", "musicImmersiveCarouselShelfRenderer"]
            )
            musicShelfRenderer = try container.decodeFirst(
                MusicShelfRenderer.self, keys: ["musicShelfRenderer"])
            musicPlaylistShelfRenderer = try container.decodeFirst(
                MusicPlaylistShelfRenderer.self, keys: ["musicPlaylistShelfRenderer"])
            musicDescriptionShelfRenderer = try container.decodeFirst(
                MusicDescriptionShelfRenderer.self, keys: ["musicDescriptionShelfRenderer"])
            musicResponsiveHeaderRenderer = try container.decodeFirst(
                MusicResponsiveHeaderRenderer.self, keys: ["musicResponsiveHeaderRenderer"])
            musicEditablePlaylistDetailHeaderRenderer = try container.decodeFirst(
                MusicEditablePlaylistDetailHeaderRenderer.self,
                keys: ["musicEditablePlaylistDetailHeaderRenderer"])
            gridRenderer = try container.decodeFirst(GridRenderer.self, keys: ["gridRenderer"])
            itemSectionRenderer = try container.decodeFirst(
                ItemSectionRenderer.self, keys: ["itemSectionRenderer"])
        }
    }
}

public struct ItemSectionRenderer: Codable, Sendable, Hashable {
    public var contents: [Content]?

    public struct Content: Codable, Sendable, Hashable {
        public var musicResponsiveListItemRenderer: MusicResponsiveListItemRenderer?
    }
}

public struct Tabs: Codable, Sendable, Hashable {
    public var tabs: [Tab]?

    public struct Tab: Codable, Sendable, Hashable {
        public var tabRenderer: TabRenderer?

        public struct TabRenderer: Codable, Sendable, Hashable {
            public var title: String?
            public var content: Content?
            public var endpoint: NavigationEndpoint?

            public struct Content: Codable, Sendable, Hashable {
                public var sectionListRenderer: SectionListRenderer?
                public var musicQueueRenderer: MusicQueueRenderer?
            }
        }
    }

    public func sectionList(at index: Int = 0) -> SectionListRenderer? {
        guard let tabs, tabs.indices.contains(index) else { return nil }
        return tabs[index].tabRenderer?.content?.sectionListRenderer
    }
}

// MARK: - Queue (next)

public struct MusicQueueRenderer: Codable, Sendable, Hashable {
    public var content: Content?

    public struct Content: Codable, Sendable, Hashable {
        public var playlistPanelRenderer: PlaylistPanelRenderer?
    }
}

public struct PlaylistPanelRenderer: Codable, Sendable, Hashable {
    public var title: String?
    public var contents: [Content]?
    public var continuations: [Continuation]?
    public var playlistId: String?

    public struct Content: Codable, Sendable, Hashable {
        public var playlistPanelVideoRenderer: PlaylistPanelVideoRenderer?
        public var automixPreviewVideoRenderer: AutomixPreviewVideoRenderer?
    }
}

public struct PlaylistPanelVideoRenderer: Codable, Sendable, Hashable {
    public var title: Runs?
    public var lengthText: Runs?
    public var longBylineText: Runs?
    public var shortBylineText: Runs?
    public var videoId: String?
    public var playlistSetVideoId: String?
    public var selected: Bool?
    public var thumbnail: Thumbnails?
    public var badges: [Badges]?
    public var navigationEndpoint: NavigationEndpoint?
    public var menu: Menu?
}

/// Placeholder shelf that only carries the endpoint used to extend a radio.
public struct AutomixPreviewVideoRenderer: Codable, Sendable, Hashable {
    public var content: Content?

    public struct Content: Codable, Sendable, Hashable {
        public var automixPlaylistVideoRenderer: AutomixPlaylistVideoRenderer?

        public struct AutomixPlaylistVideoRenderer: Codable, Sendable, Hashable {
            public var navigationEndpoint: NavigationEndpoint?
        }
    }
}
