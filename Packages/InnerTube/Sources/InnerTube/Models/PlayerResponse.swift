import Foundation

public struct PlayerResponse: Codable, Sendable {
    public var playabilityStatus: PlayabilityStatus? = nil
    public var playerConfig: PlayerConfig? = nil
    public var streamingData: StreamingData? = nil
    public var videoDetails: VideoDetails? = nil
    public var playbackTracking: PlaybackTracking? = nil

    public struct PlayabilityStatus: Codable, Sendable {
        public var status: String? = nil
        public var reason: String? = nil

        public var isPlayable: Bool { status == "OK" }
    }

    public struct PlayerConfig: Codable, Sendable {
        public var audioConfig: AudioConfig? = nil

        public struct AudioConfig: Codable, Sendable {
            public var loudnessDb: Double? = nil
            public var perceptualLoudnessDb: Double? = nil
        }
    }

    public struct StreamingData: Codable, Sendable {
        public var formats: [Format]? = nil
        public var adaptiveFormats: [Format]? = nil
        public var expiresInSeconds: String? = nil

        public struct Format: Codable, Sendable {
            public var itag: Int
            public var url: String? = nil
            public var mimeType: String? = nil
            public var bitrate: Int? = nil
            public var width: Int? = nil
            public var height: Int? = nil
            public var contentLength: String? = nil
            public var quality: String? = nil
            public var averageBitrate: Int? = nil
            public var audioQuality: String? = nil
            public var approxDurationMs: String? = nil
            public var audioSampleRate: String? = nil
            public var audioChannels: Int? = nil
            public var loudnessDb: Double? = nil
            public var signatureCipher: String? = nil
            public var audioTrack: AudioTrack? = nil

            public struct AudioTrack: Codable, Sendable {
                public var displayName: String? = nil
                public var id: String? = nil
                public var isAutoDubbed: Bool? = nil
            }

            public var isAudio: Bool { width == nil }
            /// Dubbed audio tracks are skipped in favour of the original.
            public var isOriginal: Bool { audioTrack?.isAutoDubbed != true }
            /// AVPlayer plays fragmented MP4/AAC over plain HTTP range requests;
            /// the WebM/Opus variants need extra work, so they rank lower.
            public var isMP4Audio: Bool { isAudio && mimeType?.contains("mp4") == true }
        }

        /// Highest-bitrate playable audio-only stream, preferring MP4/AAC.
        /// Formats without a `url` carry a `signatureCipher` instead and would
        /// need YouTube's player JavaScript to unscramble — we skip them and
        /// let the caller fall back to the next client.
        public var bestAudioFormat: Format? {
            let candidates = (adaptiveFormats ?? []).filter {
                $0.isAudio && $0.isOriginal && $0.url != nil
            }
            let preferred = candidates.filter(\.isMP4Audio)
            let pool = preferred.isEmpty ? candidates : preferred
            return pool.max { ($0.bitrate ?? 0) < ($1.bitrate ?? 0) }
        }
    }

    public struct VideoDetails: Codable, Sendable {
        public var videoId: String? = nil
        public var title: String? = nil
        public var author: String? = nil
        public var channelId: String? = nil
        public var lengthSeconds: String? = nil
        public var musicVideoType: String? = nil
        public var viewCount: String? = nil
        public var thumbnail: Thumbnails? = nil

        public var duration: Int? { lengthSeconds.flatMap { Int($0) } }
    }

    public struct PlaybackTracking: Codable, Sendable {
        public var videostatsPlaybackUrl: TrackingURL? = nil
        public var videostatsWatchtimeUrl: TrackingURL? = nil
        public var atrUrl: TrackingURL? = nil

        public struct TrackingURL: Codable, Sendable {
            public var baseUrl: String? = nil
        }
    }
}

/// A resolved, directly playable stream plus the metadata the player needs.
public struct PlaybackStream: Sendable, Hashable {
    public var videoId: String
    public var url: URL
    public var mimeType: String? = nil
    public var bitrate: Int? = nil
    public var duration: Int? = nil
    /// Perceptual loudness of the track in dB; negative means "louder than
    /// reference". Used for volume normalisation.
    public var loudnessDb: Double? = nil
    public var expiresAt: Date
    /// Which client produced this URL — its User-Agent has to be replayed on
    /// the media request or googlevideo rejects it.
    public var userAgent: String
    public var playbackTrackingURL: String? = nil

    public var isExpired: Bool { Date() >= expiresAt }
}
