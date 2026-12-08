import Foundation

/// Trình duyệt's switches, kept in UserDefaults: the ad blocker, no history, how far a double tap on a video jumps.
nonisolated enum BrowserPrefs {
    static let adBlockKey = "browser.adBlock"
    static let noHistoryKey = "browser.noHistory"
    static let seekKey = "browser.seek"
    /// The jumps to pick from, in seconds.
    static let steps = [5, 10, 15, 20, 30]
    static let speedKey = "browser.speed"
    /// The speeds to pick from.
    static let speeds: [Double] = [1, 1.25, 1.5, 1.75, 2]

    static var speed: Double {
        let value = UserDefaults.standard.double(forKey: speedKey)
        return speeds.contains(value) ? value : 1
    }

    static var seek: Int {
        let value = UserDefaults.standard.integer(forKey: seekKey)
        return steps.contains(value) ? value : 10
    }

    /// What was typed in the address bar: an address ("vnexpress.net", "https://…"), else a Google search.
    static func address(_ text: String) -> URL? {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return nil }
        if let url = URL(string: typed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
           url.host() != nil {
            return url
        }
        if !typed.contains(" "), typed.contains("."), !typed.hasSuffix("."),
           let url = URL(string: "https://" + typed), url.host() != nil {
            return url
        }
        var search = URLComponents(string: "https://www.google.com/search")
        search?.queryItems = [URLQueryItem(name: "q", value: typed)]
        return search?.url
    }
}

/// The tabs to put back at the next launch (not the private ones), and the one that was on screen.
nonisolated struct SavedTabs: Codable, Sendable {
    var pages: [SitePage]
    var current: Int?
}

/// A page kept in the favorites or the history.
nonisolated struct SitePage: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var url: URL
    var title: String
    var date = Date.now

    /// The site's name ("vnexpress.net"), without "www.".
    var host: String {
        let host = url.host() ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The title, or the site when the page has none.
    var name: String { title.isEmpty ? host : title }
}

/// A video of the open page that can be downloaded: a plain file, or an HLS stream (.m3u8, in pieces) that iOS
/// downloads whole (not a blob, not DASH).
nonisolated struct PageVideo: Identifiable, Hashable, Sendable {
    var id: URL { url }
    let url: URL
    /// HLS: downloaded by AVFoundation, a quality to pick when it has several.
    let stream: Bool
    /// The page (or frame) it is in: sent as the referer, so the site lets it be downloaded.
    let page: URL?
    let title: String
    let duration: Double
}

/// A video downloaded to the app's own data (never to Photos or Files).
nonisolated struct SavedVideo: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    /// The file's name in the videos folder.
    var file: String
    var page: URL?
    var date = Date.now
    var size: Int64
    var duration: Double

    var url: URL { BrowserFiles.videos.appending(path: file) }
    /// Its first picture, made once it was downloaded.
    var thumbnail: URL { BrowserFiles.videos.appending(path: (file as NSString).deletingPathExtension + ".jpg") }
}

/// Where Trình duyệt keeps its lists and videos: the app's own Application Support (not shown in Files).
nonisolated enum BrowserFiles {
    static var folder: URL { made(URL.applicationSupportDirectory.appending(path: "Browser", directoryHint: .isDirectory)) }
    static var videos: URL { made(folder.appending(path: "Videos", directoryHint: .isDirectory)) }

    private static func made(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func load<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let data = try? Data(contentsOf: folder.appending(path: name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    /// A file's size, or a folder's (a downloaded stream is a package of pieces).
    static func size(of url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        guard values?.isDirectory == true else { return Int64(values?.fileSize ?? 0) }
        var total: Int64 = 0
        if let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let file as URL in files {
                total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
        }
        return total
    }

    /// Encoded here, written on a queue of its own (in order), so a page loading never waits for the disk.
    static func save<T: Encodable>(_ value: T, _ name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let file = folder.appending(path: name)
        writer.async { try? data.write(to: file, options: .atomic) }
    }

    private static let writer = DispatchQueue(label: "vn.id.thinhnd.extension.browser-files", qos: .utility)
}
