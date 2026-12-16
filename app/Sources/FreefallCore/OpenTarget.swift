import Foundation

/// What `open "name"` means on this Mac: a plain folder or an app.
///
/// Pure: the file system is injected, so tests need no real apps. Paths
/// resolve only to existing plain folders (never a file, a package or a
/// program); names resolve to a well-known home folder ("downloads",
/// "desktop") or to `<name>.app` in the usual application folders,
/// case-insensitively. The client opens folders in Finder and apps with
/// NSWorkspace; nothing here launches anything.
public enum OpenTarget: Equatable, Sendable {
    case folder(path: String)
    case app(path: String)

    /// Spoken folder names -> path under the home folder ("" = home itself),
    /// or an absolute path.
    public static let folders: [String: String] = [
        "home": "", "home folder": "", "desktop": "Desktop", "documents": "Documents", "downloads": "Downloads",
        "pictures": "Pictures", "music": "Music", "movies": "Movies", "public": "Public",
        "applications": "/Applications",
    ]

    public static func appDirectories(home: String) -> [String] {
        ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
         home + "/Applications"]
    }

    /// - Parameters:
    ///   - isFolder: true when `path` is an existing plain folder (not a package).
    ///   - list: the entry names of a directory.
    public static func resolve(_ name: String, home: String, isFolder: (String) -> Bool,
                               list: (String) -> [String]) -> OpenTarget? {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !n.contains("\0") else { return nil }
        if n.hasPrefix("/") || n == "~" || n.hasPrefix("~/") {
            let raw = n.hasPrefix("~") ? home + n.dropFirst() : n
            let path = (raw as NSString).standardizingPath
            return isFolder(path) ? .folder(path: path) : nil
        }
        let low = n.lowercased()
        if let sub = folders[low] {
            let path = sub.hasPrefix("/") ? sub : sub.isEmpty ? home : home + "/" + sub
            if isFolder(path) { return .folder(path: path) }
        }
        guard !n.contains("/") else { return nil }
        let want = low.hasSuffix(".app") ? low : low + ".app"
        for dir in appDirectories(home: home) {
            if let hit = list(dir).first(where: { $0.lowercased() == want }) { return .app(path: dir + "/" + hit) }
        }
        return nil
    }
}

/// `open "https://site"` or `open "https://site in App"`: a web page, in the
/// default browser or the named app. http and https only, no user:password@.
/// The brain checks the same shape (commands.parse_open_url).
public struct WebOpen: Equatable, Sendable {
    public let url: URL
    public let app: String?

    public init(url: URL, app: String?) {
        self.url = url
        self.app = app
    }

    public static func parse(_ text: String) -> WebOpen? {
        let t = text.trimmingCharacters(in: .whitespaces)
        let lower = t.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else { return nil }
        var urlPart = t
        var app: String?
        if let r = t.range(of: " in ", options: .caseInsensitive) {
            urlPart = String(t[..<r.lowerBound])
            let a = t[r.upperBound...].trimmingCharacters(in: .whitespaces)
            guard !a.isEmpty, a.count <= 80 else { return nil }
            app = a
        }
        guard urlPart.rangeOfCharacter(from: CharacterSet(charactersIn: " \t\"'<>")) == nil,
              let url = URL(string: urlPart),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(), host.contains(".") || host == "localhost",
              url.user == nil, url.password == nil
        else { return nil }
        return WebOpen(url: url, app: app)
    }
}
