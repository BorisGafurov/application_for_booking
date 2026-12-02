import Foundation

enum ContactURL {
    static func phone(_ value: String) -> URL? {
        let digits = value.filter { "0123456789".contains($0) }
        guard !digits.isEmpty else { return nil }
        let prefix = value.hasPrefix("+") ? "+" : ""
        return URL(string: "tel:\(prefix)\(digits)")
    }

    static func web(_ value: String) -> URL? {
        guard let url = URL(string: value), let scheme = url.scheme,
              ["https", "http"].contains(scheme), url.host != nil else { return nil }
        return url
    }

    static func profile(_ value: String, host: String) -> URL? {
        let name = value.drop(while: { $0 == "@" })
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || "_.-".contains($0) }) else { return nil }
        return URL(string: "https://\(host)/\(name)")
    }
}
