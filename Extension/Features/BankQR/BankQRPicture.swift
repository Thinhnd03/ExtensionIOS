import CoreImage.CIFilterBuiltins
import SwiftUI

/// The code as an image, and the picture made of it.
enum BankQRPicture {
    /// The code alone, a point per square (drawn with `.interpolation(.none)`).
    static func code(_ account: ReceivingAccount, _ details: TransferDetails) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(TransferCode.text(account, details).utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage, let image = context.createCGImage(output, from: output.extent) else {
            return nil
        }
        return UIImage(cgImage: image)
    }

    /// The picture to share or save, as a file: *code*, large, on white, then who receives and how much.
    static func file(
        _ code: UIImage, _ account: ReceivingAccount, _ details: TransferDetails, _ locale: Locale
    ) -> URL? {
        let page = PicturePage(
            code: code, scale: scale, account: account, note: details.note,
            amount: details.amount.map { Money.text($0, locale) })
        let renderer = ImageRenderer(content: page)
        renderer.scale = scale
        renderer.isOpaque = true
        guard let png = renderer.uiImage?.pngData() else { return nil }
        let amount = details.amount.map { "-\($0)" } ?? ""
        return write(png, name: "qr-\(account.number)\(amount).png")
    }

    /// Made once: it is what takes time.
    private static let context = CIContext()
    /// Pixels per point: the picture is 1080 pixels wide.
    private static let scale: CGFloat = 3

    /// Only the last picture is kept, in the app's temporary folder.
    private static func write(_ png: Data, name: String) -> URL? {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "bank-qr", directoryHint: .isDirectory)
        let file = folder.appending(path: name, directoryHint: .notDirectory)
        try? files.removeItem(at: folder)
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: file)
            return file
        } catch {
            return nil
        }
    }
}

/// What the picture shows, the same whatever the phone's theme and text size.
private struct PicturePage: View {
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
