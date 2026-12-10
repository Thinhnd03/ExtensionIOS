import Foundation

/// The 41 F2L cases (F2L.json, the same data as the website's `extensions/rubik/3x3/f2l/f2l-data.ts`; numbered as
/// on SpeedCubeDB): each case's moves in groups, the cube after each move (54 letters, drawn by `CubeDiagram`), how
/// to recognise it, its group, how to make it from a solved cube; and the colours and letters of its stickers.
nonisolated struct F2LData: Decodable, Sendable {
    nonisolated struct Case: Decodable, Identifiable, Sendable {
        let id: Int
        let group: Int
        /// The moves in groups ("U", "R U' R'").
        let chunks: [String]
        let setup: String
        /// How to recognise it: Vietnamese, translated by `F2LText.description`.
        let desc: [String]
        /// The cube at the start, then after each move.
        let st: [String]

        var moves: [String] { chunks.flatMap { $0.split(separator: " ").map(String.init) } }
    }

    let cases: [Case]
    /// a b c: the corner (white, green, orange: letter G); d e: the edge (green, orange: letter C); U R F D L B: the
    /// centres; '.' (none): any colour.
    let sticker: [String: Sticker]

    static let shared: F2LData = bundledJSON("F2L") ?? F2LData(cases: [], sticker: [:])

    private init(cases: [Case], sticker: [String: Sticker]) {
        self.cases = cases
        self.sticker = sticker
    }
}

/// The F2L texts in the app's language (the data's are Vietnamese).
enum F2LText {
    static var groups: [String] {
        [
            String(localized: "Bốn thế cơ bản", bundle: .app),
            String(localized: "Ô trắng hướng sang bên", bundle: .app),
            String(localized: "Ô trắng hướng lên", bundle: .app),
            String(localized: "Góc ở tầng đáy", bundle: .app),
            String(localized: "Cạnh ở trong khe", bundle: .app),
            String(localized: "Cả hai viên ở trong khe", bundle: .app),
        ]
    }

    static func group(_ index: Int) -> String {
        groups.indices.contains(index) ? groups[index] : ""
    }

    /// The letters on the corner's and the edge's stickers: the first letter of "Góc" / "Cạnh" in the language.
    static var letters: [String: String] {
        [
            "G": String(String(localized: "Góc", bundle: .app).prefix(1)),
            "C": String(String(localized: "Cạnh", bundle: .app).prefix(1)),
        ]
    }

    static func description(_ vi: String) -> String {
        switch vi {
        case "Cạnh nằm trong khe, bị lật (hai màu ngược tâm).":
            String(localized: "Cạnh nằm trong khe, bị lật (hai màu ngược tâm).", bundle: .app)
        case "Cạnh nằm trong khe, khớp cả hai tâm.":
            String(localized: "Cạnh nằm trong khe, khớp cả hai tâm.", bundle: .app)
        case "Cạnh trên–phải, ô cam hướng lên.":
            String(localized: "Cạnh trên–phải, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–phải, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–phải, ô xanh lá hướng lên.", bundle: .app)
        case "Cạnh trên–sau, ô cam hướng lên.":
            String(localized: "Cạnh trên–sau, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–sau, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–sau, ô xanh lá hướng lên.", bundle: .app)
        case "Cạnh trên–trái, ô cam hướng lên.":
            String(localized: "Cạnh trên–trái, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–trái, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–trái, ô xanh lá hướng lên.", bundle: .app)
        case "Cạnh trên–trước, ô cam hướng lên.":
            String(localized: "Cạnh trên–trước, ô cam hướng lên.", bundle: .app)
        case "Cạnh trên–trước, ô xanh lá hướng lên.":
            String(localized: "Cạnh trên–trước, ô xanh lá hướng lên.", bundle: .app)
        case "Góc dưới–trước–phải, ô trắng hướng ra trước.":
            String(localized: "Góc dưới–trước–phải, ô trắng hướng ra trước.", bundle: .app)
        case "Góc dưới–trước–phải, ô trắng hướng sang phải.":
            String(localized: "Góc dưới–trước–phải, ô trắng hướng sang phải.", bundle: .app)
        case "Góc dưới–trước–phải, ô trắng hướng xuống đáy.":
            String(localized: "Góc dưới–trước–phải, ô trắng hướng xuống đáy.", bundle: .app)
        case "Góc trên–trước–phải, ô trắng hướng lên trên.":
            String(localized: "Góc trên–trước–phải, ô trắng hướng lên trên.", bundle: .app)
        case "Góc trên–trước–phải, ô trắng hướng ra trước.":
            String(localized: "Góc trên–trước–phải, ô trắng hướng ra trước.", bundle: .app)
        case "Góc trên–trước–phải, ô trắng hướng sang phải.":
            String(localized: "Góc trên–trước–phải, ô trắng hướng sang phải.", bundle: .app)
        default:
            vi
        }
    }

    /// A move in words: "Xoay mặt phải 90° thuận chiều kim đồng hồ."
    static func say(_ move: String) -> String {
        let face = switch move.prefix(1) {
        case "U": String(localized: "trên", bundle: .app)
        case "F": String(localized: "trước", bundle: .app)
        case "R": String(localized: "phải", bundle: .app)
        default: String(move.prefix(1))
        }
        if move.hasSuffix("2") { return String(localized: "Xoay mặt \(face) 180° (nửa vòng).", bundle: .app) }
        if move.hasSuffix("'") { return String(localized: "Xoay mặt \(face) 90° ngược chiều kim đồng hồ.", bundle: .app) }
        return String(localized: "Xoay mặt \(face) 90° thuận chiều kim đồng hồ.", bundle: .app)
    }
}
