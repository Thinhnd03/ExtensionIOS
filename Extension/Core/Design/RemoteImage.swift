import ImageIO
import SwiftUI
import UIKit

/// Pictures from the network, decoded off the main thread at the size they are shown (a 4000 px photo in a 40 pt
/// avatar costs 40 pt of memory, not 64 MB), kept in memory (NSCache) and on disk (URLCache, HTTP rules).
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let session: URLSession
    private let memory = NSCache<NSString, UIImage>()
    private var running: [String: Task<UIImage?, Never>] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 16 << 20, diskCapacity: 300 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
        memory.totalCostLimit = 80 << 20
    }

    /// The picture at *url*, at most *pixels* on its longest side.
    func image(_ url: URL, pixels: CGFloat) async -> UIImage? {
        let key = "\(url.absoluteString)#\(Int(pixels))"
        if let hit = memory.object(forKey: key as NSString) { return hit }
        if let task = running[key] { return await task.value }
        // downloads and decodes run in parallel, off this actor
        let task = Task.detached(priority: .userInitiated) { [session] () -> UIImage? in
            guard let loaded = try? await session.data(from: url) else { return nil }
            if let http = loaded.1 as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
            return Self.decode(loaded.0, pixels: pixels)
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
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, thumb as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// A picture from the network, filling its frame; *placeholder* until it arrives (or when it cannot).
struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    /// The longest side it is shown at, in points.
    var size: CGFloat = 400
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else {
                image = nil
                return
            }
            let loaded = await ImagePipeline.shared.image(url, pixels: size * scale)
            withAnimation(.easeOut(duration: 0.15)) { image = loaded }
        }
    }
}
