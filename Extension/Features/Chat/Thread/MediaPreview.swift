import Foundation
import UniformTypeIdentifiers

/// A picture, video or sound of a message, to open in Quick Look (the system's viewer, as in Files and Mail: zoom,
/// swipe to the others, share, Save to Photos, the system's player).
struct MediaItem: Identifiable, Hashable {
    enum Kind: Hashable { case image, video }
    let id: String
    let url: URL?
    let kind: Kind
    /// A picture being sent (not on the platform yet).
    var localImage: Data?

    /// The same id for the same attachment wherever it is made (the bubble, the list of a conversation's media): the
    /// message and a short fingerprint of the link (FNV-1a, the same on every launch).
    static func id(message: String, url: String?) -> String {
        guard let url else { return "\(message)-local" }
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in url.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        return "\(message)-\(String(hash, radix: 36))"
    }
}

/// Quick Look shows files on the iPhone only: each picture or video is downloaded once into the app's caches
/// (Caches/media, which iOS may empty when space runs low), under its id and its type's extension.
enum MediaCache {
    private static var folder: URL { URL.cachesDirectory.appending(path: "media", directoryHint: .isDirectory) }

    /// The files already downloaded, by item id.
    static func downloaded() -> [String: URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return Dictionary(files.map { ($0.deletingPathExtension().lastPathComponent, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// The file of an item already downloaded.
    static func cached(_ id: String) -> URL? { downloaded()[safe(id)] }

    /// The files of a conversation's pictures and videos already downloaded, oldest first.
    static func downloaded(in messages: [Message]) -> [URL] {
        let all = downloaded()
        return messages.flatMap { m in
            m.attachments
                .filter { ["image", "video", "audio"].contains($0.type) }
                .compactMap { all[safe(MediaItem.id(message: m.id, url: $0.url))] }
        }
    }

    /// The item's file, downloaded first if needed.
    static func file(for item: MediaItem) async throws -> URL {
        if let done = cached(item.id) { return done }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = item.localImage, item.url == nil {
            let target = folder.appending(path: "\(safe(item.id)).jpg")
            try data.write(to: target, options: .atomic)
            return target
        }
        guard let url = item.url else { throw URLError(.badURL) }
        let (temporary, response) = try await URLSession.shared.download(from: url)
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else {
            throw URLError(.badServerResponse)
        }
        // Quick Look knows a file by its extension: the one of the type the server sent
        let ext = response.mimeType.flatMap { UTType(mimeType: $0)?.preferredFilenameExtension }
            ?? (item.kind == .video ? "mp4" : "jpg")
        let target = folder.appending(path: "\(safe(item.id)).\(ext)")
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temporary, to: target)
        return target
    }

    private static func safe(_ id: String) -> String {
        String(id.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "_" })
    }
}
