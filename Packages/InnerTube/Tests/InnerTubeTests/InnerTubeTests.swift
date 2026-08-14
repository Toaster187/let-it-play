import Foundation
import Testing
@testable import InnerTube

@Suite("Parsing helpers")
struct ParsingHelperTests {
    @Test func parsesCookieHeader() {
        let cookies = parseCookieString("SID=abc; SAPISID=xyz123; __Secure-3PSID=def==")
        #expect(cookies["SAPISID"] == "xyz123")
        #expect(cookies["__Secure-3PSID"] == "def==")
        #expect(cookies.count == 3)
    }

    @Test func parsesDurations() {
        #expect("3:45".parsedDurationSeconds == 225)
        #expect("1:02:03".parsedDurationSeconds == 3723)
        #expect("42".parsedDurationSeconds == 42)
        #expect("Album".parsedDurationSeconds == nil)
    }

    @Test func splitsRunsBySeparator() {
        let runs = [
            Run(text: "Artist", navigationEndpoint: nil),
            Run(text: " • ", navigationEndpoint: nil),
            Run(text: "Album", navigationEndpoint: nil),
            Run(text: " • ", navigationEndpoint: nil),
            Run(text: "3:45", navigationEndpoint: nil),
        ]
        let parts = runs.splitBySeparator()
        #expect(parts.count == 3)
        #expect(parts[0].first?.text == "Artist")
        #expect(parts[2].first?.text == "3:45")
    }

    @Test func keepsOddElements() {
        let runs = [
            Run(text: "A", navigationEndpoint: nil),
            Run(text: ", ", navigationEndpoint: nil),
            Run(text: "B", navigationEndpoint: nil),
        ]
        #expect(runs.oddElements().map(\.text) == ["A", "B"])
    }
}

@Suite("Stream selection")
struct StreamSelectionTests {
    private func format(
        itag: Int,
        mime: String,
        bitrate: Int,
        width: Int? = nil,
        url: String? = "https://example.com/stream"
    ) -> PlayerResponse.StreamingData.Format {
        PlayerResponse.StreamingData.Format(
            itag: itag, url: url, mimeType: mime, bitrate: bitrate, width: width
        )
    }

    @Test func prefersHighestBitrateMP4Audio() {
        let data = PlayerResponse.StreamingData(adaptiveFormats: [
            format(itag: 137, mime: "video/mp4", bitrate: 3_000_000, width: 1920),
            format(itag: 139, mime: "audio/mp4; codecs=\"mp4a.40.5\"", bitrate: 48_000),
            format(itag: 140, mime: "audio/mp4; codecs=\"mp4a.40.2\"", bitrate: 128_000),
            format(itag: 251, mime: "audio/webm; codecs=\"opus\"", bitrate: 160_000),
        ])
        #expect(data.bestAudioFormat?.itag == 140)
    }

    @Test func fallsBackToWebmWhenNoMP4Audio() {
        let data = PlayerResponse.StreamingData(adaptiveFormats: [
            format(itag: 251, mime: "audio/webm; codecs=\"opus\"", bitrate: 160_000),
        ])
        #expect(data.bestAudioFormat?.itag == 251)
    }

    @Test func skipsCipheredFormats() {
        // No `url` means the format is signature-ciphered: unusable without
        // running YouTube's player JS, so the caller must try another client.
        let data = PlayerResponse.StreamingData(adaptiveFormats: [
            format(itag: 140, mime: "audio/mp4", bitrate: 128_000, url: nil),
        ])
        #expect(data.bestAudioFormat == nil)
    }
}

@Suite("Renderer decoding")
struct RendererDecodingTests {
    @Test func decodesRenamedThumbnailRenderer() throws {
        let json = """
        { "croppedSquareThumbnailRenderer": { "thumbnail": { "thumbnails": [
            { "url": "https://example.com/small.jpg", "width": 60, "height": 60 },
            { "url": "https://example.com/large.jpg", "width": 544, "height": 544 }
        ] } } }
        """
        let renderer = try JSONDecoder().decode(ThumbnailRenderer.self, from: Data(json.utf8))
        #expect(renderer.url == "https://example.com/large.jpg")
    }

    @Test func decodesRadioContinuationAlias() throws {
        let json = """
        [{ "nextRadioContinuationData": { "continuation": "token-123" } }]
        """
        let continuations = try JSONDecoder().decode([Continuation].self, from: Data(json.utf8))
        #expect(continuations.token == "token-123")
    }

    @Test func parsesSongRow() throws {
        let json = """
        {
          "flexColumns": [
            { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [{ "text": "Song Title" }] } } },
            { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [
                { "text": "Artist Name", "navigationEndpoint": { "browseEndpoint": { "browseId": "UC123" } } },
                { "text": " • " },
                { "text": "Album Name", "navigationEndpoint": { "browseEndpoint": { "browseId": "MPREb_1" } } },
                { "text": " • " },
                { "text": "3:45" }
            ] } } }
          ],
          "playlistItemData": { "videoId": "abc123" },
          "thumbnail": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
              { "url": "https://example.com/art.jpg" }
          ] } } },
          "badges": [{ "musicInlineBadgeRenderer": { "icon": { "iconType": "MUSIC_EXPLICIT_BADGE" } } }]
        }
        """
        let renderer = try JSONDecoder().decode(
            MusicResponsiveListItemRenderer.self, from: Data(json.utf8))
        let song = try #require(ItemParser.song(from: renderer))
        #expect(song.id == "abc123")
        #expect(song.title == "Song Title")
        #expect(song.artists.first?.name == "Artist Name")
        #expect(song.album?.id == "MPREb_1")
        #expect(song.duration == 225)
        #expect(song.explicit)
    }
}
