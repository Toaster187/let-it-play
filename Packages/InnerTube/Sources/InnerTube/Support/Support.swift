import Foundation
import CryptoKit

// MARK: - Cookies

/// Splits a raw `Cookie:` header value (what WKWebView hands us after login)
/// into a name → value map. Only the SAPISID entry is actually read, but the
/// whole string is replayed verbatim on authenticated requests.
public func parseCookieString(_ cookie: String) -> [String: String] {
    var result: [String: String] = [:]
    for pair in cookie.split(separator: ";") {
        let trimmed = pair.trimmingCharacters(in: .whitespaces)
        guard let separator = trimmed.firstIndex(of: "=") else { continue }
        let name = String(trimmed[trimmed.startIndex..<separator])
        let value = String(trimmed[trimmed.index(after: separator)...])
        guard !name.isEmpty else { continue }
        result[name] = value
    }
    return result
}

func sha1Hex(_ input: String) -> String {
    Insecure.SHA1.hash(data: Data(input.utf8))
        .map { String(format: "%02x", $0) }
        .joined()
}

// MARK: - Text helpers

extension String {
    /// `"3:45"` / `"1:02:03"` → seconds. YouTube renders durations as plain
    /// colon-separated text, there is no numeric field to read instead.
    var parsedDurationSeconds: Int? {
        let parts = split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
        return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }
}

extension Array where Element == Run {
    /// InnerTube joins logically separate fields (artist • album • duration)
    /// into one flat run list with `" • "` separators.
    func splitBySeparator() -> [[Run]] {
        var result: [[Run]] = []
        var current: [Run] = []
        for run in self {
            if run.text == " • " {
                result.append(current)
                current = []
            } else {
                current.append(run)
            }
        }
        result.append(current)
        return result
    }

    /// Every second run is a `", "` filler between real entries.
    func oddElements() -> [Run] {
        enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
    }
}

// MARK: - Decoding helpers

extension KeyedDecodingContainer where Key == AnyCodingKey {
    /// Decodes the first key that is present. InnerTube renames renderers
    /// without changing their shape (`musicThumbnailRenderer` →
    /// `croppedSquareThumbnailRenderer`, …); Convx handles this with
    /// kotlinx's `@JsonNames`, Swift needs it spelled out.
    func decodeFirst<T: Decodable>(_ type: T.Type, keys: [String]) throws -> T? {
        for key in keys {
            guard let codingKey = AnyCodingKey(stringValue: key),
                  contains(codingKey) else { continue }
            if let value = try decodeIfPresent(T.self, forKey: codingKey) {
                return value
            }
        }
        return nil
    }
}

public struct AnyCodingKey: CodingKey, Sendable {
    public var stringValue: String
    public var intValue: Int?

    public init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = nil
    }

    public init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}
