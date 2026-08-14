import Foundation

public struct Context: Codable, Sendable {
    public struct Client: Codable, Sendable {
        public var clientName: String
        public var clientVersion: String
        public var osName: String?
        public var osVersion: String?
        public var deviceMake: String?
        public var deviceModel: String?
        public var androidSdkVersion: String?
        public var gl: String
        public var hl: String
        public var visitorData: String?
    }

    public struct User: Codable, Sendable {
        public var onBehalfOfUser: String?
    }

    public struct ThirdParty: Codable, Sendable {
        public var embedUrl: String
    }

    public var client: Client
    public var user: User
    public var thirdParty: ThirdParty?
}

struct BrowseBody: Encodable {
    var context: Context
    var browseId: String?
    var params: String?
    var continuation: String?
}

struct SearchBody: Encodable {
    var context: Context
    var query: String?
    var params: String?
}

struct PlayerBody: Encodable {
    struct PlaybackContext: Encodable {
        struct ContentPlaybackContext: Encodable {
            var signatureTimestamp: Int
        }
        var contentPlaybackContext: ContentPlaybackContext
    }

    struct ServiceIntegrityDimensions: Encodable {
        var poToken: String
    }

    var context: Context
    var videoId: String
    var playlistId: String?
    var playbackContext: PlaybackContext?
    var serviceIntegrityDimensions: ServiceIntegrityDimensions?
    var contentCheckOk = true
    var racyCheckOk = true
}

struct NextBody: Encodable {
    var context: Context
    var videoId: String?
    var playlistId: String?
    var playlistSetVideoId: String?
    var index: Int?
    var params: String?
    var continuation: String?
}

struct AccountMenuBody: Encodable {
    var context: Context
}

struct SearchSuggestionsBody: Encodable {
    var context: Context
    var input: String
}

struct GetQueueBody: Encodable {
    var context: Context
    var videoIds: [String]?
    var playlistId: String?
}

struct LikeBody: Encodable {
    struct Target: Encodable {
        var videoId: String?
        var playlistId: String?
    }
    var context: Context
    var target: Target
}

struct CreatePlaylistBody: Encodable {
    var context: Context
    var title: String
    var privacyStatus = "PRIVATE"
}

struct EditPlaylistBody: Encodable {
    /// The `browse/edit_playlist` endpoint takes a heterogeneous action list;
    /// each action only carries the fields its `action` string needs.
    struct Action: Encodable {
        var action: String
        var addedVideoId: String?
        var removedVideoId: String?
        var setVideoId: String?
        var playlistName: String?

        static func add(videoId: String) -> Action {
            Action(action: "ACTION_ADD_VIDEO", addedVideoId: videoId)
        }

        static func remove(videoId: String, setVideoId: String) -> Action {
            Action(action: "ACTION_REMOVE_VIDEO", removedVideoId: videoId, setVideoId: setVideoId)
        }

        static func rename(_ name: String) -> Action {
            Action(action: "ACTION_SET_PLAYLIST_NAME", playlistName: name)
        }
    }

    var context: Context
    var playlistId: String
    var actions: [Action]
}

struct DeletePlaylistBody: Encodable {
    var context: Context
    var playlistId: String
}

struct FeedbackBody: Encodable {
    var context: Context
    var feedbackTokens: [String]
}
