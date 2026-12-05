import ImageIO
import SwiftUI
import UIKit

/// Pictures from the network, decoded off the main thread at the size they are shown (a 4000 px photo in a 40 pt
/// avatar costs 40 pt of memory, not 64 MB), kept in memory (NSCache) and on disk (URLCache, HTTP rules).
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let session: URLSession
    /// NSCache is thread-safe: `cached` reads it at once from the main thread (no await, no empty first frame).
    private nonisolated(unsafe) let memory = NSCache<NSString, UIImage>()
    private var running: [String: Task<UIImage?, Never>] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 300 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
        memory.totalCostLimit = 80 << 20
    }

    private nonisolated static func key(_ url: URL, _ pixels: CGFloat) -> String { "\(url.absoluteString)#\(Int(pixels))" }

    /// The picture if it is already in memory, right now.
    nonisolated func cached(_ url: URL?, pixels: CGFloat) -> UIImage? {
        guard let url else { return nil }
        return memory.object(forKey: Self.key(url, pixels) as NSString)
    }

    /// The picture at *url*, at most *pixels* on its longest side.
    func image(_ url: URL, pixels: CGFloat) async -> UIImage? {
        let key = Self.key(url, pixels)
        if let hit = memory.object(forKey: key as NSString) { return hit }
        if let task = running[key] { return await task.value }
        // downloads and decodes run in parallel, off this actor
        let task = Task.detached(priority: .userInitiated) { [session] () -> UIImage? in
            // a failure for a moment (no network, a timeout, the server or Telegram busy: 5xx, 429) is tried again,
            // twice, 1 s then 3 s later; a picture that is not there (404, 403) is not
            for attempt in 0..<3 {
                if attempt > 0 {
                    try? await Task.sleep(for: .seconds(attempt == 1 ? 1 : 3))
                    if Task.isCancelled { return nil }
                }
                guard let loaded = try? await session.data(from: url) else { continue }
                if let http = loaded.1 as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    if http.statusCode >= 500 || http.statusCode == 429 { continue }
                    return nil
                }
                return Self.decode(loaded.0, pixels: pixels)
            }
            return nil
        }
        running[key] = task
        let image = await task.value
        running[key] = nil
        if let image {
            let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
            memory.setObject(image, forKey: key as NSString, cost: cost)
        }
        return image
    }

    nonisolated static func decode(_ data: Data, pixels: CGFloat) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumb: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, pixels),
        ]
        if let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumb as CFDictionary) { return UIImage(cgImage: cg) }
        return UIImage(data: data) // a format ImageIO cannot make a thumbnail of: as it is
    }
}

/// A picture from the network, filling its frame; *placeholder* until it arrives (or when it cannot).
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    /// Tried in order when *url* gives nothing (another size or format of the same picture).
    var fallbacks: [URL] = []
    /// The longest side it is shown at, in points.
    var size: CGFloat = 400
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?

    var body: some View {
        // already in memory: shown in this very frame (no placeholder flash when a screen opens)
        let shown = image ?? ImagePipeline.shared.cached(url, pixels: size * scale)
        ZStack {
            if let shown {
                Image(uiImage: shown)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            if image == nil, let hit = ImagePipeline.shared.cached(url, pixels: size * scale) {
                image = hit
                return
            }
            var loaded: UIImage?
            for link in [url].compactMap({ $0 }) + fallbacks {
                loaded = await ImagePipeline.shared.image(link, pixels: size * scale)
                if loaded != nil || Task.isCancelled { break }
            }
            withAnimation(.easeOut(duration: 0.15)) { image = loaded }
        }
    }
}
