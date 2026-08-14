import Foundation
import os

public enum InnerTubeError: Error, LocalizedError, Sendable {
    case invalidURL
    case http(status: Int, body: String?)
    case notPlayable(reason: String?)
    case noAudioStream
    case emptyResponse
    case notLoggedIn

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "Ungültige Anfrage-URL."
        case .http(let status, let body): "YouTube antwortete mit \(status). \(body ?? "")"
        case .notPlayable(let reason): reason ?? "Dieser Titel ist nicht abspielbar."
        case .noAudioStream: "Kein abspielbarer Audio-Stream gefunden."
        case .emptyResponse: "Leere Antwort von YouTube."
        case .notLoggedIn: "Nicht angemeldet."
        }
    }
}

/// Raw access to the InnerTube endpoints: builds requests, signs them, retries
/// them. It knows nothing about what the responses mean — that is `YouTube`'s
/// job. Ported from Convx `innertube/InnerTube.kt`.
actor InnerTubeAPI {
    var locale: YouTubeLocale = .current
    var visitorData: String?
    var dataSyncId: String?
    var useLoginForBrowse = false

    private(set) var cookie: String?
    private var cookieMap: [String: String] = [:]

    private let session: URLSession
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()
    private let log = Logger(subsystem: "app.letitplay.innertube", category: "network")

    init() {
        let configuration = URLSessionConfiguration.default
        // We manage the session cookie by hand (it comes from the login
        // WebView). Letting URLSession also inject its own cookie jar produces
        // duplicate, sometimes stale, Cookie headers.
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpAdditionalHeaders = ["Accept": "application/json"]
        configuration.timeoutIntervalForRequest = 30
        configuration.waitsForConnectivity = true
        configuration.requestCachePolicy = .useProtocolCachePolicy
        session = URLSession(configuration: configuration)
    }

    func setCookie(_ value: String?) {
        cookie = value
        cookieMap = value.map(parseCookieString) ?? [:]
    }

    func setVisitorData(_ value: String?) { visitorData = value }
    func setDataSyncId(_ value: String?) { dataSyncId = value }
    func setLocale(_ value: YouTubeLocale) { locale = value }
    func setUseLoginForBrowse(_ value: Bool) { useLoginForBrowse = value }

    var isLoggedIn: Bool { cookieMap["SAPISID"] != nil }

    // MARK: - Request building

    private func makeRequest(
        path: String,
        client: YouTubeClient,
        setLogin: Bool,
        queryItems: [URLQueryItem] = []
    ) throws -> URLRequest {
        let base = path.hasPrefix("https://")
            ? URL(string: path)
            : URL(string: path, relativeTo: YouTubeClient.apiURLYouTubeMusic)
        guard let base, var components = URLComponents(url: base, resolvingAgainstBaseURL: true) else {
            throw InnerTubeError.invalidURL
        }
        var items = components.queryItems ?? []
        items.append(URLQueryItem(name: "prettyPrint", value: "false"))
        items.append(contentsOf: queryItems)
        components.queryItems = items
        guard let url = components.url else { throw InnerTubeError.invalidURL }

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "X-Goog-Api-Format-Version")
        // Not a typo: the Client-Name header carries the numeric client id.
        request.setValue(client.clientId, forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(client.clientVersion, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue(YouTubeClient.originYouTubeMusic, forHTTPHeaderField: "X-Origin")
        request.setValue(YouTubeClient.refererYouTubeMusic, forHTTPHeaderField: "Referer")
        request.setValue(client.userAgent, forHTTPHeaderField: "User-Agent")
        if let visitorData {
            request.setValue(visitorData, forHTTPHeaderField: "X-Goog-Visitor-Id")
        }
        if setLogin, client.loginSupported, let cookie {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
            if let sapisid = cookieMap["SAPISID"] {
                // Google's SAPISIDHASH scheme: SHA-1 over "<unix time> <SAPISID> <origin>".
                let timestamp = Int(Date().timeIntervalSince1970)
                let hash = sha1Hex("\(timestamp) \(sapisid) \(YouTubeClient.originYouTubeMusic)")
                request.setValue("SAPISIDHASH \(timestamp)_\(hash)", forHTTPHeaderField: "Authorization")
            }
        }
        return request
    }

    private func send<Response: Decodable>(
        _ request: URLRequest,
        as type: Response.Type
    ) async throws -> Response {
        let data = try await sendRaw(request)
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            log.error("Decoding \(String(describing: type)) failed: \(error.localizedDescription)")
            throw error
        }
    }

    /// Retries transient failures only: network errors, 429 and 5xx. A 400/403
    /// is a real client error and retrying it just burns attempts. Mutations
    /// deliberately do not go through this — see `YouTube.likeVideo`.
    private func sendRaw(_ request: URLRequest, maxAttempts: Int = 3) async throws -> Data {
        var delay: UInt64 = 500_000_000
        var attempt = 0
        while true {
            attempt += 1
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { return data }
                if (200..<300).contains(http.statusCode) { return data }
                let retryable = http.statusCode == 429 || (500..<600).contains(http.statusCode)
                guard retryable, attempt < maxAttempts else {
                    throw InnerTubeError.http(
                        status: http.statusCode,
                        body: String(data: data.prefix(512), encoding: .utf8)
                    )
                }
                let retryAfter = (http.value(forHTTPHeaderField: "Retry-After")).flatMap(Double.init)
                try await Task.sleep(nanoseconds: retryAfter.map { UInt64($0 * 1_000_000_000) } ?? delay)
            } catch let error as URLError {
                guard attempt < maxAttempts, error.code != .cancelled else { throw error }
                try await Task.sleep(nanoseconds: delay)
            }
            delay *= 2
        }
    }

    private func post<Body: Encodable, Response: Decodable>(
        _ path: String,
        client: YouTubeClient,
        body: Body,
        setLogin: Bool = false,
        queryItems: [URLQueryItem] = []
    ) async throws -> Response {
        var request = try makeRequest(path: path, client: client, setLogin: setLogin, queryItems: queryItems)
        request.httpMethod = "POST"
        request.httpBody = try encoder.encode(body)
        return try await send(request, as: Response.self)
    }

    func context(for client: YouTubeClient, authenticated: Bool) -> Context {
        client.context(
            locale: locale,
            visitorData: visitorData,
            dataSyncId: authenticated ? dataSyncId : nil
        )
    }

    // MARK: - Endpoints

    func browse(
        client: YouTubeClient = .webRemix,
        browseId: String? = nil,
        params: String? = nil,
        continuation: String? = nil,
        setLogin: Bool = false
    ) async throws -> BrowseResponse {
        let authenticated = setLogin || useLoginForBrowse
        return try await post(
            "browse",
            client: client,
            body: BrowseBody(
                context: context(for: client, authenticated: authenticated),
                browseId: browseId,
                params: params,
                continuation: continuation
            ),
            setLogin: authenticated
        )
    }

    func search(
        client: YouTubeClient = .webRemix,
        query: String? = nil,
        params: String? = nil,
        continuation: String? = nil
    ) async throws -> SearchResponse {
        var queryItems: [URLQueryItem] = []
        if let continuation {
            queryItems = [
                URLQueryItem(name: "continuation", value: continuation),
                URLQueryItem(name: "ctoken", value: continuation),
            ]
        }
        return try await post(
            "search",
            client: client,
            body: SearchBody(
                context: context(for: client, authenticated: useLoginForBrowse),
                query: query,
                params: params
            ),
            setLogin: useLoginForBrowse,
            queryItems: queryItems
        )
    }

    func searchSuggestions(
        client: YouTubeClient = .webRemix,
        input: String
    ) async throws -> SearchSuggestionsResponse {
        try await post(
            "music/get_search_suggestions",
            client: client,
            body: SearchSuggestionsBody(
                context: context(for: client, authenticated: false),
                input: input
            )
        )
    }

    func player(
        client: YouTubeClient,
        videoId: String,
        playlistId: String? = nil
    ) async throws -> PlayerResponse {
        var context = context(for: client, authenticated: true)
        if client.isEmbedded {
            context.thirdParty = Context.ThirdParty(
                embedUrl: "https://www.youtube.com/watch?v=\(videoId)"
            )
        }
        return try await post(
            "player",
            client: client,
            body: PlayerBody(context: context, videoId: videoId, playlistId: playlistId),
            setLogin: true
        )
    }

    func next(
        client: YouTubeClient = .webRemix,
        videoId: String?,
        playlistId: String?,
        playlistSetVideoId: String?,
        index: Int?,
        params: String?,
        continuation: String? = nil
    ) async throws -> NextResponse {
        try await post(
            "next",
            client: client,
            body: NextBody(
                context: context(for: client, authenticated: true),
                videoId: videoId,
                playlistId: playlistId,
                playlistSetVideoId: playlistSetVideoId,
                index: index,
                params: params,
                continuation: continuation
            ),
            setLogin: true
        )
    }

    func getQueue(videoIds: [String]?, playlistId: String?) async throws -> GetQueueResponse {
        try await post(
            "music/get_queue",
            client: .webRemix,
            body: GetQueueBody(
                context: context(for: .webRemix, authenticated: false),
                videoIds: videoIds,
                playlistId: playlistId
            )
        )
    }

    func accountMenu() async throws -> AccountMenuResponse {
        try await post(
            "account/account_menu",
            client: .webRemix,
            body: AccountMenuBody(context: context(for: .webRemix, authenticated: true)),
            setLogin: true
        )
    }

    func feedback(tokens: [String]) async throws -> Data {
        var request = try makeRequest(path: "feedback", client: .webRemix, setLogin: true)
        request.httpMethod = "POST"
        request.httpBody = try encoder.encode(
            FeedbackBody(
                context: context(for: .webRemix, authenticated: true),
                feedbackTokens: tokens
            )
        )
        return try await sendRaw(request, maxAttempts: 1)
    }

    /// Mutations run with `maxAttempts: 1`: a retry after a timeout can
    /// double-apply an edit the server already accepted (liking twice, adding
    /// a track twice).
    func mutate<Body: Encodable>(path: String, body: Body) async throws -> Data {
        var request = try makeRequest(path: path, client: .webRemix, setLogin: true)
        request.httpMethod = "POST"
        request.httpBody = try encoder.encode(body)
        return try await sendRaw(request, maxAttempts: 1)
    }

    /// The visitor id is not exposed by any JSON endpoint; it is embedded in
    /// the service-worker bootstrap payload, which is a JS array prefixed with
    /// five junk characters.
    func fetchVisitorData() async throws -> String {
        var request = try makeRequest(
            path: "https://music.youtube.com/sw.js_data",
            client: .webRemix,
            setLogin: false
        )
        request.httpMethod = "GET"
        let data = try await sendRaw(request)
        guard let text = String(data: data, encoding: .utf8), text.count > 5 else {
            throw InnerTubeError.emptyResponse
        }
        let json = String(text.dropFirst(5))
        guard let parsed = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [Any],
              let first = parsed.first as? [Any],
              let candidates = first.dropFirst(2).first as? [Any]
        else { throw InnerTubeError.emptyResponse }
        guard let match = candidates.compactMap({ $0 as? String })
            .first(where: { $0.hasPrefix("Cgt") || $0.hasPrefix("Cgs") })
        else { throw InnerTubeError.emptyResponse }
        return match
    }

    /// Tells YouTube the track started playing. Without it, plays do not show
    /// up in the account's history and recommendations stay stale.
    func registerPlayback(url: String, cpn: String, playlistId: String?) async throws {
        var queryItems = [
            URLQueryItem(name: "ver", value: "2"),
            URLQueryItem(name: "c", value: YouTubeClient.webRemix.clientName),
            URLQueryItem(name: "cpn", value: cpn),
        ]
        if let playlistId {
            queryItems.append(URLQueryItem(name: "list", value: playlistId))
            queryItems.append(URLQueryItem(
                name: "referrer",
                value: "https://music.youtube.com/playlist?list=\(playlistId)"
            ))
        }
        var request = try makeRequest(
            path: url,
            client: .webRemix,
            setLogin: true,
            queryItems: queryItems
        )
        request.httpMethod = "GET"
        _ = try await sendRaw(request, maxAttempts: 1)
    }
}
