import Foundation

public struct ArtistRef: Codable, Sendable, Hashable {
    public var name: String
    public var id: String?

    public init(name: String, id: String?) {
        self.name = name
        self.id = id
    }
}

public struct AlbumRef: Codable, Sendable, Hashable {
    public var name: String
    public var id: String

    public init(name: String, id: String) {
        self.name = name
        self.id = id
    }
}

public struct SongItem: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var artists: [ArtistRef]
    public var album: AlbumRef?
    public var duration: Int?
    public var musicVideoType: String?
    public var thumbnail: String?
    public var explicit: Bool = false
    public var endpoint: WatchEndpoint?
    public var setVideoId: String?
    public var libraryAddToken: String?
    public var libraryRemoveToken: String?

    /// An actual music video rather than an album track — Convx lets users
    /// filter these out, since they duplicate the audio version.
    public var isVideoSong: Bool {
        guard let musicVideoType else { return false }
        return musicVideoType != WatchEndpoint.musicVideoTypeATV
    }

    public var artistsText: String { artists.map(\.name).joined(separator: ", ") }
    public var shareLink: String { "https://music.youtube.com/watch?v=\(id)" }
}

public struct AlbumItem: Codable, Sendable, Hashable, Identifiable {
    public var browseId: String
    public var playlistId: String?
    public var title: String
    public var artists: [ArtistRef]?
    public var year: Int?
    public var thumbnail: String?
    public var explicit: Bool = false
    public var description: String?

    public var id: String { browseId }
    public var artistsText: String { (artists ?? []).map(\.name).joined(separator: ", ") }
    public var shareLink: String { "https://music.youtube.com/playlist?list=\(playlistId ?? browseId)" }
}

public struct PlaylistItem: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var author: ArtistRef?
    public var songCountText: String?
    public var thumbnail: String?
    public var playEndpoint: WatchEndpoint?
    public var shuffleEndpoint: WatchEndpoint?
    public var radioEndpoint: WatchEndpoint?
    public var isEditable: Bool = false

    public var shareLink: String { "https://music.youtube.com/playlist?list=\(id)" }
}

public struct ArtistItem: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var thumbnail: String?
    public var channelId: String?
    public var playEndpoint: WatchEndpoint?
    public var shuffleEndpoint: WatchEndpoint?
    public var radioEndpoint: WatchEndpoint?

    public var shareLink: String { "https://music.youtube.com/channel/\(id)" }
}

/// The four things a YT Music shelf can contain. Convx models this as a sealed
/// class; an enum is the Swift equivalent and switches exhaustively in views.
public enum YTItem: Sendable, Hashable, Identifiable {
    case song(SongItem)
    case album(AlbumItem)
    case artist(ArtistItem)
    case playlist(PlaylistItem)

    public var id: String {
        switch self {
        case .song(let item): "song:\(item.id)"
        case .album(let item): "album:\(item.browseId)"
        case .artist(let item): "artist:\(item.id)"
        case .playlist(let item): "playlist:\(item.id)"
        }
    }

    public var title: String {
        switch self {
        case .song(let item): item.title
        case .album(let item): item.title
        case .artist(let item): item.title
        case .playlist(let item): item.title
        }
    }

    public var subtitle: String? {
        switch self {
        case .song(let item): item.artistsText
        case .album(let item): item.artistsText.isEmpty ? nil : item.artistsText
        case .artist: nil
        case .playlist(let item): item.author?.name ?? item.songCountText
        }
    }

    public var thumbnail: String? {
        switch self {
        case .song(let item): item.thumbnail
        case .album(let item): item.thumbnail
        case .artist(let item): item.thumbnail
        case .playlist(let item): item.thumbnail
        }
    }

    public var explicit: Bool {
        switch self {
        case .song(let item): item.explicit
        case .album(let item): item.explicit
        case .artist, .playlist: false
        }
    }

    public var songItem: SongItem? {
        if case .song(let item) = self { return item }
        return nil
    }

    /// Artists and albums are shown as circles/squares respectively in YT Music.
    public var isCircularArtwork: Bool {
        if case .artist = self { return true }
        return false
    }
}

extension Array where Element == YTItem {
    public func filterExplicit(_ enabled: Bool) -> [YTItem] {
        enabled ? filter { !$0.explicit } : self
    }

    public func filterVideoSongs(_ disableVideos: Bool) -> [YTItem] {
        guard disableVideos else { return self }
        return filter { item in
            guard case .song(let song) = item else { return true }
            return !song.isVideoSong
        }
    }
}

// MARK: - Artwork sizing

public enum ImageURL {
    /// YouTube artwork URLs carry their size in the path (`…=w544-h544-l90-rj`
    /// or `…/sddefault.jpg`). Rewriting it avoids downloading 1000px art for a
    /// 60pt row — noticeably cheaper on a grid-heavy iPad layout.
    public static func resized(_ urlString: String?, size: Int) -> URL? {
        guard let urlString else { return nil }
        if let range = urlString.range(of: "=w") {
            let base = String(urlString[urlString.startIndex..<range.lowerBound])
            return URL(string: "\(base)=w\(size)-h\(size)-l90-rj")
        }
        if urlString.contains("/vi/") || urlString.contains("/vi_webp/") {
            return URL(string: urlString)
        }
        return URL(string: urlString)
    }
}
