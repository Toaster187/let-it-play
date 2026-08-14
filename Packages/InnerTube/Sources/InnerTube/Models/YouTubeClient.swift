import Foundation

/// One of YouTube's own front-end clients. InnerTube keys most of its
/// behaviour off which client is asking: `WEB_REMIX` (music.youtube.com) is the
/// only one that browses the music catalogue properly, while the mobile clients
/// are the ones that hand back plain, ready-to-play stream URLs.
///
/// Ported from Convx `innertube/models/YouTubeClient.kt`. The version strings
/// go stale — when playback starts failing across the board, these are the
/// first thing to bump.
public struct YouTubeClient: Sendable, Hashable {
    public let clientName: String
    public let clientVersion: String
    public let clientId: String
    public let userAgent: String
    public var osName: String?
    public var osVersion: String?
    public var deviceMake: String?
    public var deviceModel: String?
    public var androidSdkVersion: String?
    public var friendlyName: String?
    public var loginSupported: Bool = false
    public var loginRequired: Bool = false
    public var useSignatureTimestamp: Bool = false
    public var isEmbedded: Bool = false
    public var useWebPoTokens: Bool = false

    public func context(locale: YouTubeLocale, visitorData: String?, dataSyncId: String?) -> Context {
        Context(
            client: Context.Client(
                clientName: clientName,
                clientVersion: clientVersion,
                osName: osName,
                osVersion: osVersion,
                deviceMake: deviceMake,
                deviceModel: deviceModel,
                androidSdkVersion: androidSdkVersion,
                gl: locale.gl,
                hl: locale.hl,
                visitorData: visitorData
            ),
            user: Context.User(onBehalfOfUser: loginSupported ? dataSyncId : nil)
        )
    }

    public static let userAgentWeb =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0"
    public static let originYouTubeMusic = "https://music.youtube.com"
    public static let refererYouTubeMusic = "\(originYouTubeMusic)/"
    public static let apiURLYouTubeMusic = URL(string: "\(originYouTubeMusic)/youtubei/v1/")!

    public static let web = YouTubeClient(
        clientName: "WEB",
        clientVersion: "2.20260213.00.00",
        clientId: "1",
        userAgent: userAgentWeb
    )

    /// music.youtube.com itself — everything catalogue- and account-shaped.
    public static let webRemix = YouTubeClient(
        clientName: "WEB_REMIX",
        clientVersion: "1.20260213.01.00",
        clientId: "67",
        userAgent: userAgentWeb,
        loginSupported: true,
        useSignatureTimestamp: true,
        useWebPoTokens: true
    )

    /// The YouTube iOS app. Returns unsigned stream URLs, which is what lets us
    /// play without running YouTube's signature-deciphering JavaScript.
    public static let ios = YouTubeClient(
        clientName: "IOS",
        clientVersion: "21.03.1",
        clientId: "5",
        userAgent: "com.google.ios.youtube/21.03.1 (iPhone16,2; U; CPU iOS 18_2 like Mac OS X;)",
        osVersion: "18.2.22C152"
    )

    /// Same trick as `ios`, reported as an iPad.
    public static let ipadOS = YouTubeClient(
        clientName: "IOS",
        clientVersion: "21.03.3",
        clientId: "5",
        userAgent: "com.google.ios.youtube/21.03.3 (iPad7,6; U; CPU iPadOS 17_7_10 like Mac OS X; en-US)",
        osName: "iPadOS",
        osVersion: "17.7.10.21H450",
        deviceMake: "Apple",
        deviceModel: "iPad7,6",
        friendlyName: "iPadOS"
    )

    /// Non-adaptive bitrate, which Convx notes fixes audio stuttering on YT
    /// Music. Used as the first playback fallback when `ios` is refused.
    public static let androidVR = YouTubeClient(
        clientName: "ANDROID_VR",
        clientVersion: "1.43.32",
        clientId: "28",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.43.32 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/107.0.5284.2)",
        osName: "Android",
        osVersion: "12",
        deviceMake: "Oculus",
        deviceModel: "Quest 3",
        androidSdkVersion: "32",
        friendlyName: "Android VR 1.43"
    )

    /// Bypasses age restrictions without a login.
    public static let tvEmbedded = YouTubeClient(
        clientName: "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
        clientVersion: "2.0",
        clientId: "85",
        userAgent: "Mozilla/5.0 (PlayStation; PlayStation 4/12.02) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.4 Safari/605.1.15",
        loginSupported: true,
        useSignatureTimestamp: true,
        isEmbedded: true
    )

    /// Tried in order until one returns a playable response. Mirrors Convx's
    /// fallback chain: the iOS clients cover the normal case, Android VR picks
    /// up tracks the iOS client refuses, the embedded TV client covers
    /// age-restricted material.
    public static let playbackChain: [YouTubeClient] = [.ipadOS, .ios, .androidVR, .tvEmbedded]
}

public struct YouTubeLocale: Sendable, Hashable, Codable {
    public var gl: String
    public var hl: String

    public init(gl: String, hl: String) {
        self.gl = gl
        self.hl = hl
    }

    public static var current: YouTubeLocale {
        let locale = Locale.current
        return YouTubeLocale(
            gl: locale.region?.identifier ?? "US",
            hl: locale.identifier(.bcp47)
        )
    }
}
