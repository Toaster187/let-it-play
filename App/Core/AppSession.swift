import Foundation
import InnerTube
import Security
import os

/// Owns the signed-in YouTube session: persists the credentials the login
/// WebView produced and pushes them into `YouTube.shared`.
///
/// Convx keeps the same three values (cookie, visitorData, dataSyncId) in
/// DataStore. Here the cookie goes to the Keychain — it is a live Google
/// session credential — while the two non-secret ids sit in UserDefaults.
@MainActor
@Observable
final class AppSession {
    enum State: Equatable {
        case restoring
        case signedOut
        case signedIn(AccountInfo)
    }

    private(set) var state: State = .restoring
    private(set) var lastError: String?

    private let defaults = UserDefaults.standard
    private let log = Logger(subsystem: "app.letitplay", category: "session")

    private enum Keys {
        static let cookie = "innertube.cookie"
        static let visitorData = "innertube.visitorData"
        static let dataSyncId = "innertube.dataSyncId"
    }

    var account: AccountInfo? {
        if case .signedIn(let info) = state { return info }
        return nil
    }

    var isSignedIn: Bool { account != nil }

    // MARK: - Lifecycle

    func restore() async {
        guard let cookie = Keychain.string(for: Keys.cookie), !cookie.isEmpty else {
            state = .signedOut
            return
        }
        await apply(
            cookie: cookie,
            visitorData: defaults.string(forKey: Keys.visitorData),
            dataSyncId: defaults.string(forKey: Keys.dataSyncId)
        )
    }

    /// Called by `LoginView` once the WebView has a session.
    func signIn(cookie: String, visitorData: String?, dataSyncId: String?) async {
        Keychain.set(cookie, for: Keys.cookie)
        defaults.set(visitorData, forKey: Keys.visitorData)
        defaults.set(dataSyncId, forKey: Keys.dataSyncId)
        await apply(cookie: cookie, visitorData: visitorData, dataSyncId: dataSyncId)
    }

    func signOut() async {
        Keychain.remove(Keys.cookie)
        defaults.removeObject(forKey: Keys.visitorData)
        defaults.removeObject(forKey: Keys.dataSyncId)
        await YouTube.shared.configure(cookie: nil, visitorData: nil, dataSyncId: nil)
        state = .signedOut
    }

    private func apply(cookie: String, visitorData: String?, dataSyncId: String?) async {
        await YouTube.shared.configure(
            cookie: cookie,
            visitorData: visitorData,
            dataSyncId: dataSyncId
        )
        // A blank visitor id poisons every later request (search and playback
        // start failing and stay broken), so fetch one rather than continuing
        // without it.
        if visitorData?.isEmpty != false {
            do {
                let fresh = try await YouTube.shared.refreshVisitorData()
                defaults.set(fresh, forKey: Keys.visitorData)
            } catch {
                log.error("visitorData refresh failed: \(error.localizedDescription)")
            }
        }
        do {
            let info = try await YouTube.shared.accountInfo()
            lastError = nil
            state = .signedIn(info)
        } catch {
            // Expired cookie: drop it so the user is asked to sign in again
            // instead of hitting silent failures on every screen.
            log.error("accountInfo failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
            Keychain.remove(Keys.cookie)
            state = .signedOut
        }
    }
}

// MARK: - Keychain

enum Keychain {
    private static let service = "app.letitplay.innertube"

    static func string(for key: String) -> String? {
        var query = baseQuery(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String, for key: String) {
        let query = baseQuery(key)
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            // The session must survive a reboot for the app to come back
            // signed in, but never leave the device via a backup.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            SecItemAdd(query.merging(attributes) { $1 } as CFDictionary, nil)
        }
    }

    static func remove(_ key: String) {
        SecItemDelete(baseQuery(key) as CFDictionary)
    }

    private static func baseQuery(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}
