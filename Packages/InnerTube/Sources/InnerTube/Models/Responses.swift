import Foundation

public struct BrowseResponse: Codable, Sendable {
    public var contents: Contents?
    public var continuationContents: ContinuationContents?
    public var onResponseReceivedActions: [ResponseAction]?
    public var header: Header?
    public var microformat: Microformat?
    public var background: ThumbnailRenderer?

    public struct Contents: Codable, Sendable {
        public var singleColumnBrowseResultsRenderer: Tabs?
        public var twoColumnBrowseResultsRenderer: TwoColumn?
        public var sectionListRenderer: SectionListRenderer?

        public struct TwoColumn: Codable, Sendable {
            public var tabs: [Tabs.Tab]?
            public var secondaryContents: SecondaryContents?

            public struct SecondaryContents: Codable, Sendable {
                public var sectionListRenderer: SectionListRenderer?
            }
        }
    }

    public struct ContinuationContents: Codable, Sendable {
        public var sectionListContinuation: SectionListRenderer?
        public var musicPlaylistShelfContinuation: MusicPlaylistShelfRenderer?
        public var musicShelfContinuation: MusicShelfRenderer?
        public var gridContinuation: GridRenderer?
    }

    public struct ResponseAction: Codable, Sendable {
        public var appendContinuationItemsAction: AppendAction?

        public struct AppendAction: Codable, Sendable {
            public var continuationItems: [SectionListRenderer.Content]?
        }
    }

    public struct Header: Codable, Sendable {
        public var musicHeaderRenderer: MusicHeaderRenderer?
        public var musicImmersiveHeaderRenderer: MusicImmersiveHeaderRenderer?
        public var musicVisualHeaderRenderer: MusicVisualHeaderRenderer?
        public var musicDetailHeaderRenderer: MusicResponsiveHeaderRenderer?

        public struct MusicHeaderRenderer: Codable, Sendable {
            public var title: Runs?
        }

        /// Artist pages.
        public struct MusicImmersiveHeaderRenderer: Codable, Sendable {
            public var title: Runs?
            public var description: Runs?
            public var thumbnail: ThumbnailRenderer?
            public var foregroundThumbnail: ThumbnailRenderer?
            public var playButton: Button?
            public var startRadioButton: Button?
            public var subscriptionButton: SubscriptionButton?

            public struct SubscriptionButton: Codable, Sendable {
                public var subscribeButtonRenderer: SubscribeButtonRenderer?

                public struct SubscribeButtonRenderer: Codable, Sendable {
                    public var subscribed: Bool?
                    public var channelId: String?
                    public var subscriberCountText: Runs?
                }
            }
        }

        public struct MusicVisualHeaderRenderer: Codable, Sendable {
            public var title: Runs?
            public var foregroundThumbnail: ThumbnailRenderer?
            public var thumbnail: ThumbnailRenderer?
        }
    }

    public struct Microformat: Codable, Sendable {
        public var microformatDataRenderer: MicroformatDataRenderer?

        public struct MicroformatDataRenderer: Codable, Sendable {
            public var urlCanonical: String?
        }
    }
}

public struct SearchResponse: Codable, Sendable {
    public var contents: Contents?
    public var continuationContents: ContinuationContents?

    public struct Contents: Codable, Sendable {
        public var tabbedSearchResultsRenderer: Tabs?
    }

    public struct ContinuationContents: Codable, Sendable {
        public var musicShelfContinuation: MusicShelfRenderer?
    }
}

public struct SearchSuggestionsResponse: Codable, Sendable {
    public var contents: [Content]?

    public struct Content: Codable, Sendable {
        public var searchSuggestionsSectionRenderer: SectionRenderer?

        public struct SectionRenderer: Codable, Sendable {
            public var contents: [Suggestion]?

            public struct Suggestion: Codable, Sendable {
                public var searchSuggestionRenderer: SearchSuggestionRenderer?
                public var musicResponsiveListItemRenderer: MusicResponsiveListItemRenderer?

                public struct SearchSuggestionRenderer: Codable, Sendable {
                    public var suggestion: Runs?
                    public var navigationEndpoint: NavigationEndpoint?
                }
            }
        }
    }
}

public struct NextResponse: Codable, Sendable {
    public var contents: Contents?
    public var continuationContents: ContinuationContents?
    public var currentVideoEndpoint: NavigationEndpoint?

    public struct Contents: Codable, Sendable {
        public var singleColumnMusicWatchNextResultsRenderer: SingleColumn?

        public struct SingleColumn: Codable, Sendable {
            public var tabbedRenderer: TabbedRenderer?

            public struct TabbedRenderer: Codable, Sendable {
                public var watchNextTabbedResultsRenderer: Tabs?
            }
        }
    }

    public struct ContinuationContents: Codable, Sendable {
        public var playlistPanelContinuation: PlaylistPanelRenderer?
    }
}

public struct GetQueueResponse: Codable, Sendable {
    public var queueDatas: [QueueData]?

    public struct QueueData: Codable, Sendable {
        public var content: PlaylistPanelRenderer.Content?
    }
}

public struct AccountMenuResponse: Codable, Sendable {
    public var actions: [Action]?

    public struct Action: Codable, Sendable {
        public var openPopupAction: OpenPopupAction?

        public struct OpenPopupAction: Codable, Sendable {
            public var popup: Popup?

            public struct Popup: Codable, Sendable {
                public var multiPageMenuRenderer: MultiPageMenuRenderer?

                public struct MultiPageMenuRenderer: Codable, Sendable {
                    public var header: MenuHeader?

                    public struct MenuHeader: Codable, Sendable {
                        public var activeAccountHeaderRenderer: ActiveAccountHeaderRenderer?

                        public struct ActiveAccountHeaderRenderer: Codable, Sendable {
                            public var accountName: Runs?
                            public var email: Runs?
                            public var channelHandle: Runs?
                            public var accountPhoto: Thumbnails?
                        }
                    }
                }
            }
        }
    }

    public var accountInfo: AccountInfo? {
        guard let header = actions?.first?.openPopupAction?.popup?
            .multiPageMenuRenderer?.header?.activeAccountHeaderRenderer,
            let name = header.accountName?.text
        else { return nil }
        return AccountInfo(
            name: name,
            email: header.email?.text,
            channelHandle: header.channelHandle?.text,
            thumbnailURL: header.accountPhoto?.best,
            dataSyncId: nil
        )
    }
}

public struct AccountInfo: Codable, Sendable, Hashable, Identifiable {
    public var name: String
    public var email: String?
    public var channelHandle: String?
    public var thumbnailURL: String?
    public var dataSyncId: String?

    public var id: String { dataSyncId ?? channelHandle ?? name }

    public init(
        name: String,
        email: String? = nil,
        channelHandle: String? = nil,
        thumbnailURL: String? = nil,
        dataSyncId: String? = nil
    ) {
        self.name = name
        self.email = email
        self.channelHandle = channelHandle
        self.thumbnailURL = thumbnailURL
        self.dataSyncId = dataSyncId
    }
}
