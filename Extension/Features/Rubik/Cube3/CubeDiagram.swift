import SwiftUI

/// A 3×3 cube state drawn (`Cube3Geometry`): seen from above-front-right, from straight above with the top layer's
/// sides around (`top`: OLL, PLL), from another side (`view`: from below, the left, the back), or all six faces laid
/// flat (`net`). Each letter of the state takes its colour and its letter from the step's `stickers` (the letter shown
/// through `letters`, in the app's language; "•" a dot); letters without a sticker are grey. Fitted in the room given.
struct CubeDiagram: View {
    let state: String
    let stickers: [String: Sticker]
    var letters: [String: String] = [:]
    var net = false
    var top = false
    /// Another side seen instead of above-front-right (the step's own).
    var view: [Cube3Geometry.Piece]? = nil

    var body: some View {
        let geometry = Cube3Geometry.shared
        let pieces = net ? geometry.net : top ? geometry.rim : view ?? geometry.geo
        let box = net ? Cube3Geometry.netBox : Cube3Geometry.geoBox
        let marks = Array(state)
        Canvas { context, size in
            let scale = min(size.width / box.width, size.height / box.height)
            let origin = CGPoint(x: (size.width - box.width * scale) / 2, y: (size.height - box.height * scale) / 2)
            func place(_ point: CGPoint) -> CGPoint {
                CGPoint(x: origin.x + point.x * scale, y: origin.y + point.y * scale)
            }
            for piece in pieces {
                guard let first = piece.points.first else { continue }
                var path = Path()
                path.move(to: place(first))
                for point in piece.points.dropFirst() { path.addLine(to: place(point)) }
                path.closeSubpath()
                let sticker = piece.index < marks.count ? stickers[String(marks[piece.index])] : nil
                context.fill(path, with: .color(Color(hex: sticker?.color ?? geometry.grey[piece.face] ?? "#c5cfd3")))
                context.stroke(
                    path, with: .color(Color(hex: "#526771")),
                    style: StrokeStyle(lineWidth: 1.1 * scale, lineJoin: .round))
                if let sticker, sticker.letter == "•" {
                    let r = 4.25 * scale
                    let at = place(piece.label)
                    context.fill(
                        Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)),
                        with: .color(Color(hex: "#145344")))
                } else if let sticker, !sticker.letter.isEmpty {
                    let letter = letters[sticker.letter] ?? sticker.letter
                    context.draw(
                        Text(verbatim: letter)
                            .font(.system(size: (net ? 12 : 8.2) * scale, weight: .bold))
                            .foregroundStyle(Color(hex: "#163338")),
                        at: place(piece.label))
                }
            }
        }
        .aspectRatio(box.width / box.height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text("Hình khối Rubik"))
    }
}
