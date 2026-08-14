import Foundation

/// Turns raw renderers into `YTItem`s. Ported from Convx's `SearchPage`,
/// `HomePage` and `RelatedPage` companions, which all do this same job for the
/// two item renderers YT Music uses.
public enum ItemParser {

    // MARK: - List rows (search results, playlist tracks, library lists)

    public static func item(from renderer: MusicResponsiveListItemRenderer) -> YTItem? {
        guard let secondary = renderer.column(1)?.splitBySeparator() else { return nil }

        if renderer.isArtist {
            return artist(from: renderer).map(YTItem.artist)
        }
        if renderer.isAlbum {
            return album(from: renderer, secondary: secondary).map(YTItem.album)
        }
        if renderer.isPlaylist {
            return playlist(from: renderer, secondary: secondary).map(YTItem.playlist)
        }
        if renderer.isSong {
            return song(from: renderer, secondary: secondary).map(YTItem.song)
        }
        return nil
    }

    public static func song(from renderer: MusicResponsiveListItemRenderer) -> SongItem? {
        guard let secondary = renderer.column(1)?.splitBySeparator() else { return nil }
        return song(from: renderer, secondary: secondary)
    }

    private static func song(
        from renderer: MusicResponsiveListItemRenderer,
        secondary: [[Run]]
    ) -> SongItem? {
        guard let videoId = renderer.videoId,
              let title = renderer.column(0)?.first?.text
        else { return nil }

        let tokens = renderer.menu?.libraryTokens ?? (nil, nil)
        // The artist run list is `Artist • Album • Duration`, but shelves drop
        // whichever part they do not have, so each piece is looked up by shape
        // rather than by index.
        let artists = (secondary.first ?? []).oddElements().map {
            ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
        }
        let album = secondary.dropFirst().first?.first.flatMap { run -> AlbumRef? in
            guard let browseId = run.navigationEndpoint?.browseEndpoint?.browseId else { return nil }
            return AlbumRef(name: run.text, id: browseId)
        }
        let duration = secondary.last?.first?.text.parsedDurationSeconds
            ?? renderer.fixedColumns?.first?.runs?.first?.text.parsedDurationSeconds

        return SongItem(
            id: videoId,
            title: title,
            artists: artists,
            album: album,
            duration: duration,
            musicVideoType: renderer.musicVideoType,
            thumbnail: renderer.thumbnail?.url,
            explicit: renderer.isExplicit,
            endpoint: renderer.navigationEndpoint?.watchEndpoint ?? renderer.overlay?.playEndpoint?.watchEndpoint,
            setVideoId: renderer.playlistItemData?.playlistSetVideoId,
            libraryAddToken: tokens.add,
            libraryRemoveToken: tokens.remove
        )
    }

    private static func album(
        from renderer: MusicResponsiveListItemRenderer,
        secondary: [[Run]]
    ) -> AlbumItem? {
        guard let browseId = renderer.navigationEndpoint?.browseEndpoint?.browseId,
              let title = renderer.column(0)?.first?.text
        else { return nil }
        return AlbumItem(
            browseId: browseId,
            playlistId: renderer.overlay?.playEndpoint?.anyWatchEndpoint?.playlistId,
            title: title,
            artists: secondary.dropFirst().first?.oddElements().map {
                ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
            },
            year: secondary.dropFirst(2).first?.first?.text.flatMap { Int($0) },
            thumbnail: renderer.thumbnail?.url,
            explicit: renderer.isExplicit
        )
    }

    private static func artist(from renderer: MusicResponsiveListItemRenderer) -> ArtistItem? {
        guard let browseId = renderer.navigationEndpoint?.browseEndpoint?.browseId,
              let title = renderer.column(0)?.first?.text
        else { return nil }
        return ArtistItem(
            id: browseId,
            title: title,
            thumbnail: renderer.thumbnail?.url,
            shuffleEndpoint: renderer.menu?.endpoint(iconType: "MUSIC_SHUFFLE")?.anyWatchEndpoint,
            radioEndpoint: renderer.menu?.endpoint(iconType: "MIX")?.anyWatchEndpoint
        )
    }

    private static func playlist(
        from renderer: MusicResponsiveListItemRenderer,
        secondary: [[Run]]
    ) -> PlaylistItem? {
        guard let browseId = renderer.navigationEndpoint?.browseEndpoint?.browseId,
              let title = renderer.column(0)?.first?.text
        else { return nil }
        return PlaylistItem(
            id: String(browseId.trimmingPrefix("VL")),
            title: title,
            author: secondary.first?.first.map {
                ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
            },
            songCountText: renderer.column(1)?.last?.text,
            thumbnail: renderer.thumbnail?.url,
            playEndpoint: renderer.overlay?.playEndpoint?.anyWatchEndpoint,
            shuffleEndpoint: renderer.menu?.endpoint(iconType: "MUSIC_SHUFFLE")?.anyWatchEndpoint,
            radioEndpoint: renderer.menu?.endpoint(iconType: "MIX")?.anyWatchEndpoint
        )
    }

    // MARK: - Cards (home carousels, grids, related)

    public static func item(from renderer: MusicTwoRowItemRenderer) -> YTItem? {
        guard let title = renderer.title?.text else { return nil }
        let subtitleRuns = (renderer.subtitle?.runs ?? []).oddElements()

        if renderer.isSong {
            guard let videoId = renderer.navigationEndpoint?.watchEndpoint?.videoId else { return nil }
            // A card's subtitle mixes artists and the album with no separator
            // marker, so they are told apart by browseId prefix: albums are
            // `MPREb_…`, channels `UC…`.
            let artistRuns = subtitleRuns.filter { run in
                guard let browseId = run.navigationEndpoint?.browseEndpoint?.browseId else { return false }
                return browseId.hasPrefix("UC") || !browseId.hasPrefix("MPREb_")
            }
            let artists = artistRuns.isEmpty
                ? subtitleRuns.first.map { [ArtistRef(name: $0.text, id: nil)] } ?? []
                : artistRuns.map { ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId) }
            let album = subtitleRuns.first {
                $0.navigationEndpoint?.browseEndpoint?.browseId?.hasPrefix("MPREb_") == true
            }.flatMap { run -> AlbumRef? in
                guard let id = run.navigationEndpoint?.browseEndpoint?.browseId else { return nil }
                return AlbumRef(name: run.text, id: id)
            }
            return .song(SongItem(
                id: videoId,
                title: title,
                artists: artists,
                album: album,
                duration: nil,
                musicVideoType: renderer.musicVideoType,
                thumbnail: renderer.thumbnailRenderer?.url,
                explicit: renderer.isExplicit,
                endpoint: renderer.navigationEndpoint?.watchEndpoint
            ))
        }

        if renderer.isAlbum {
            guard let browseId = renderer.navigationEndpoint?.browseEndpoint?.browseId else { return nil }
            return .album(AlbumItem(
                browseId: browseId,
                playlistId: renderer.thumbnailOverlay?.playEndpoint?.anyWatchEndpoint?.playlistId,
                title: title,
                // The first subtitle run is the item type ("Album", "Single").
                artists: Array(subtitleRuns.dropFirst()).map {
                    ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
                },
                year: subtitleRuns.last.flatMap { Int($0.text) },
                thumbnail: renderer.thumbnailRenderer?.url,
                explicit: renderer.isExplicit
            ))
        }

        if renderer.isArtist {
            guard let browseId = renderer.navigationEndpoint?.browseEndpoint?.browseId else { return nil }
            return .artist(ArtistItem(
                id: browseId,
                title: title,
                thumbnail: renderer.thumbnailRenderer?.url,
                shuffleEndpoint: renderer.menu?.endpoint(iconType: "MUSIC_SHUFFLE")?.anyWatchEndpoint,
                radioEndpoint: renderer.menu?.endpoint(iconType: "MIX")?.anyWatchEndpoint
            ))
        }

        if renderer.isPlaylist {
            guard let browseId = renderer.navigationEndpoint?.browseEndpoint?.browseId else { return nil }
            return .playlist(PlaylistItem(
                id: String(browseId.trimmingPrefix("VL")),
                title: title,
                author: subtitleRuns.first.map {
                    ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
                },
                songCountText: subtitleRuns.last?.text,
                thumbnail: renderer.thumbnailRenderer?.url,
                playEndpoint: renderer.thumbnailOverlay?.playEndpoint?.anyWatchEndpoint,
                shuffleEndpoint: renderer.menu?.endpoint(iconType: "MUSIC_SHUFFLE")?.anyWatchEndpoint,
                radioEndpoint: renderer.menu?.endpoint(iconType: "MIX")?.anyWatchEndpoint
            ))
        }

        return nil
    }

    // MARK: - Queue rows (next / get_queue)

    public static func song(from renderer: PlaylistPanelVideoRenderer) -> SongItem? {
        guard let videoId = renderer.videoId ?? renderer.navigationEndpoint?.watchEndpoint?.videoId,
              let title = renderer.title?.text
        else { return nil }
        let byline = (renderer.longBylineText?.runs ?? renderer.shortBylineText?.runs ?? [])
            .splitBySeparator()
        let artists = (byline.first ?? []).oddElements().map {
            ArtistRef(name: $0.text, id: $0.navigationEndpoint?.browseEndpoint?.browseId)
        }
        let album = byline.dropFirst().first?.first.flatMap { run -> AlbumRef? in
            guard let id = run.navigationEndpoint?.browseEndpoint?.browseId,
                  id.hasPrefix("MPRE") else { return nil }
            return AlbumRef(name: run.text, id: id)
        }
        return SongItem(
            id: videoId,
            title: title,
            artists: artists,
            album: album,
            duration: renderer.lengthText?.text?.parsedDurationSeconds,
            musicVideoType: renderer.navigationEndpoint?.musicVideoType,
            thumbnail: renderer.thumbnail?.best,
            explicit: renderer.badges?.contains { $0.isExplicit } == true,
            endpoint: renderer.navigationEndpoint?.watchEndpoint,
            setVideoId: renderer.playlistSetVideoId
        )
    }
}
