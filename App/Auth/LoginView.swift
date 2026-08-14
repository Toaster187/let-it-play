import SwiftUI
import WebKit

/// Google sign-in in a WebView, the same approach Convx's `LoginScreen` takes:
/// there is no public OAuth scope for YouTube Music's InnerTube endpoints, so
/// the session cookie the browser ends up with *is* the credential.
struct LoginView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var isFinishing = false

    var body: some View {
        NavigationStack {
            ZStack {
                LoginWebView { result in
                    guard !isFinishing else { return }
                    isFinishing = true
                    Task {
                        await session.signIn(
                            cookie: result.cookie,
                            visitorData: result.visitorData,
                            dataSyncId: result.dataSyncId
                        )
                        dismiss()
                    }
                }
                .ignoresSafeArea(edges: .bottom)

                if isFinishing {
                    ProgressView("Anmeldung wird abgeschlossen …")
                        .padding(24)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                }
            }
            .navigationTitle("Bei YouTube Music anmelden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
    }
}

struct LoginResult: Sendable {
    var cookie: String
    var visitorData: String?
    var dataSyncId: String?
}

struct LoginWebView: UIViewRepresentable {
    let onSuccess: (LoginResult) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSuccess: onSuccess)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        // Google blocks sign-in from clients it reads as an embedded webview,
        // so we present as a desktop browser.
        webView.customUserAgent = Self.desktopUserAgent
        webView.load(URLRequest(url: Self.loginURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static let loginURL = URL(
        string: "https://accounts.google.com/ServiceLogin?ltmpl=music&service=youtube"
            + "&continue=https%3A%2F%2Fmusic.youtube.com%2F"
    )!

    static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
        + "(KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onSuccess: (LoginResult) -> Void
        private var didReport = false

        init(onSuccess: @escaping (LoginResult) -> Void) {
            self.onSuccess = onSuccess
        }

        private static func evaluateString(on webView: WKWebView, _ script: String) async -> String? {
            guard let value = try? await webView.evaluateJavaScript(script),
                  let string = value as? String,
                  !string.isEmpty
            else { return nil }
            return string
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !didReport,
                  let url = webView.url,
                  url.absoluteString.hasPrefix("https://music.youtube.com")
            else { return }

            Task { @MainActor in
                let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
                let relevant = cookies.filter {
                    $0.domain.contains("youtube.com") || $0.domain.contains("google.com")
                }
                // The cookie header is only usable once the account cookies are
                // actually set — a logged-out music.youtube.com also loads fine.
                guard relevant.contains(where: { $0.name == "SAPISID" }) else { return }
                let header = relevant.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")

                // Both ids live on YouTube's own JS config object; there is no
                // HTTP header or cookie carrying them.
                let visitorData = await Self.evaluateString(
                    on: webView, "window.yt?.config_?.VISITOR_DATA ?? ''")
                let dataSyncId = await Self.evaluateString(
                    on: webView, "window.yt?.config_?.DATASYNC_ID ?? ''")

                guard !didReport else { return }
                didReport = true
                onSuccess(
                    LoginResult(cookie: header, visitorData: visitorData, dataSyncId: dataSyncId)
                )
            }
        }
    }
}
