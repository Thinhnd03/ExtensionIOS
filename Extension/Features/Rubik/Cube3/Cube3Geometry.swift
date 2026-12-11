import CoreGraphics
import Foundation

/// How a 3×3 cube is drawn (Cube3.json, the same as the website's `extensions/rubik/3x3/cube3-geometry.ts`): seen
/// from above-front-right (27 stickers, a 150 × 145 box), from straight above with the top layer's sides around (21,
/// same box: OLL, PLL) or all six faces laid flat (54 stickers, 316 × 232). A
/// state is 54 letters; each piece is drawn from the letter at its index, coloured by the step's own stickers (F2L's
/// corner and edge…); letters without a sticker are grey (a grey per face).
nonisolated struct Cube3Geometry: Decodable, Sendable {
    /// One sticker drawn: its index in a state, its polygon, where its letter goes, its face.
    nonisolated struct Piece: Decodable, Sendable {
        let index: Int
        let points: [CGPoint]
        let label: CGPoint
        let face: String

        init(from decoder: Decoder) throws {
            var row = try decoder.unkeyedContainer()
            index = try row.decode(Int.self)
            points = try row.decode(String.self).split(separator: " ").compactMap { pair in
                let xy = pair.split(separator: ",").compactMap { Double($0) }
                return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
            }
            label = CGPoint(x: try row.decode(Double.self), y: try row.decode(Double.self))
            face = try row.decode(String.self)
        }
    }

    let geo: [Piece]
    let net: [Piece]
    let rim: [Piece]
    let grey: [String: String]

    static let geoBox = CGSize(width: 150, height: 145)
    static let netBox = CGSize(width: 316, height: 232)

    static let shared: Cube3Geometry = bundledJSON("Cube3") ?? Cube3Geometry(geo: [], net: [], rim: [], grey: [:])

    private init(geo: [Piece], net: [Piece], rim: [Piece], grey: [String: String]) {
        self.geo = geo
        self.net = net
        self.rim = rim
        self.grey = grey
    }
}

/// A sticker of a part's data: its colour ("#RRGGBB") and its letter on the picture ("" none).
nonisolated struct Sticker: Decodable, Sendable {
    let color: String
    let letter: String

    init(from decoder: Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        color = try pair.decode(String.self)
        letter = try pair.decode(String.self)
    }
}

/// A JSON file of the app's bundle, decoded (nil when missing or wrong).
nonisolated func bundledJSON<T: Decodable>(_ name: String, as type: T.Type = T.self) -> T? {
    guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
          let data = try? Data(contentsOf: url)
    else { return nil }
    return try? JSONDecoder().decode(type, from: data)
}
