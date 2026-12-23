import CoreImage.CIFilterBuiltins
import SwiftUI

/// The code on screen, and the picture of it to share or save: the code, large, on white, then who receives and how
/// much.
struct BankQRPicture {
    /// The code alone, a point per square (drawn with `.interpolation(.none)`).
    let code: UIImage
    let png: Data
    /// The same picture as a file: what the share sheet gives every app.
    let file: URL?

    /// Drawn at 3 pixels per point: 1080 pixels wide.
    private static let scale: CGFloat = 3

    init?(account: ReceivingAccount, details: TransferDetails, locale: Locale) {
        guard let code = Self.code(TransferCode.text(account, details)) else { return nil }
        let card = PictureCard(
            code: code, scale: Self.scale, account: account, note: details.note,
            amount: details.amount.map { Money.text($0, locale) })
        let renderer = ImageRenderer(content: card)
        renderer.scale = Self.scale
        renderer.isOpaque = true
        guard let png = renderer.uiImage?.pngData() else { return nil }
        self.code = code
        self.png = png
        file = Self.write(png, account: account, amount: details.amount)
    }

    private static func code(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let image = CIContext().createCGImage(output, from: output.extent)
        else { return nil }
        return UIImage(cgImage: image)
    }

    /// Only the last one is kept, in the app's temporary folder.
    private static func write(_ png: Data, account: ReceivingAccount, amount: Int?) -> URL? {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "bank-qr", directoryHint: .isDirectory)
        try? files.removeItem(at: folder)
        let name = "qr-\(account.number)" + (amount.map { "-\($0)" } ?? "") + ".png"
        let file = folder.appending(path: name, directoryHint: .notDirectory)
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: file)
            return file
        } catch {
            return nil
        }
    }
}

/// The picture itself, the same whatever the phone's theme and text size.
private struct PictureCard: View {
    let code: UIImage
    let scale: CGFloat
    let account: ReceivingAccount
    let note: String
    let amount: String?

    private static let width: CGFloat = 360

    var body: some View {
        VStack(spacing: Space.s) {
            Image(uiImage: code)
                .interpolation(.none)
                .resizable()
                .frame(width: side, height: side)
            Text(verbatim: account.number).font(.system(size: 19, weight: .bold))
            Text(verbatim: account.bank?.name ?? "")
            if !account.holder.isEmpty { Text(verbatim: account.holder) }
            if let amount { Text(verbatim: amount).font(.system(size: 18, weight: .bold)) }
            if !note.isEmpty { Text(verbatim: note) }
        }
        .font(.system(size: 14))
        .foregroundStyle(.black)
        .multilineTextAlignment(.center)
        .padding(Space.xl)
        .frame(width: Self.width)
        .background(.white)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
    }

    /// From margin to margin, in whole pixels per square: sharp edges, read at once.
    private var side: CGFloat {
        let squares = CGFloat(max(code.cgImage?.width ?? 1, 1))
        return ((Self.width - 2 * Space.xl) * scale / squares).rounded(.down) * squares / scale
    }
}
