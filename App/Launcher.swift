import Foundation

enum WebAddress {
    static func allowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return false }
        return !host.contains(" ") && !host.contains("@")
    }

    static func resolve(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.rangeOfCharacter(from: .controlCharacters) == nil,
              !text.contains("\\"), !text.hasPrefix("//") else { return nil }
        let explicit = text.lowercased().hasPrefix("https://")
        if !explicit && text.range(of: #"^[a-zA-Z][a-zA-Z0-9+.-]*:"#,
                                   options: .regularExpression) != nil { return nil }
        if explicit || (!text.contains(" ") && text.contains(".")) {
            guard let url = URL(string: explicit ? text : "https://" + text, encodingInvalidCharacters: false),
                  allowed(url), explicit || url.host?.contains(".") == true else { return nil }
            return url
        }
        guard !text.contains("://"), !text.contains("@") else { return nil }
        var parts = URLComponents(string: "https://duckduckgo.com/")
        parts?.queryItems = [URLQueryItem(name: "q", value: text)]
        let query = parts?.percentEncodedQuery
        parts?.percentEncodedQuery = query?.replacingOccurrences(of: "+", with: "%2B")
        return parts?.url
    }
}

enum Launcher {
    static let web = URL(string: "https://chatgpt.com/")!
    static let shortcutName = "LavOS ChatGPT"

    static var shortcut: URL {
        var parts = URLComponents()
        parts.scheme = "shortcuts"
        parts.host = "run-shortcut"
        parts.queryItems = [URLQueryItem(name: "name", value: shortcutName)]
        return parts.url!
    }

    static func selection(afterSwipe distance: Double, current: Int) -> Int {
        if distance >= 36 { return 1 }
        if distance <= -36 { return 0 }
        return current
    }
}
