import Photos
import UIKit

/// Saving to Photos with the "add only" permission (the app never reads the library).
enum PhotoSaver {
    static func allowed() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return status == .authorized || status == .limited
    }

    /// A picture from the network, at full size.
    static func saveImage(from url: URL) async -> Bool {
        guard await allowed(), let loaded = try? await URLSession.shared.data(from: url) else { return false }
        let data = loaded.0
        return await save { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil) }
    }

    /// A picture made by the app, in a file.
    static func saveImage(at file: URL) async -> Bool {
        guard await allowed() else { return false }
        return await save { PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL: file) }
    }

    /// A video file (moved into the library's own storage by Photos).
    static func saveVideo(at file: URL) async -> Bool {
        guard await allowed() else { return false }
        return await save { PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: file) }
    }

    private static func save(_ change: @escaping @Sendable () -> Void) async -> Bool {
        do {
            try await PHPhotoLibrary.shared().performChanges(change)
            return true
        } catch {
            return false
        }
    }
}
