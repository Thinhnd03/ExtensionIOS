import Foundation

/// One CFOP step's data (Cross.json, F2L.json, OLL.json, PLL.json in each step's folder; the same as the website's
/// `extensions/rubik/3x3/cfop/<step>/<step>-data.ts`): its cases in the source's order, each one's moves in groups,
/// the cube after each move (54 letters, drawn by `CubeDiagram`), how to recognise it, its group, how to make it from
/// a solved cube; the colours and letters of its stickers; and whether its pictures look from above (OLL, PLL).
nonisolated struct CFOPData: Decodable, Sendable {
    nonisolated struct Case: Decodable, Identifiable, Sendable {
        let id: Int
        /// Its name (Vietnamese, translated by the step; "" when the step numbers its cases).
        let name: String
        let group: Int
        /// The moves in groups ("U", "R U' R'").
        let chunks: [String]
        let setup: String
        /// How to recognise it: Vietnamese, translated by the step's `description`.
        let desc: [String]
        /// The cube at the start, then after each move.
        let st: [String]

        var moves: [String] { chunks.flatMap { $0.split(separator: " ").map(String.init) } }

        /// 01, 02…
        var number: String { id < 10 ? "0\(id)" : "\(id)" }

        private enum Keys: String, CodingKey { case id, name, group, chunks, setup, desc, st }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            id = try c.decode(Int.self, forKey: .id)
            name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
            group = try c.decode(Int.self, forKey: .group)
            chunks = try c.decode([String].self, forKey: .chunks)
            setup = try c.decode(String.self, forKey: .setup)
            desc = try c.decode([String].self, forKey: .desc)
            st = try c.decode([String].self, forKey: .st)
        }
    }

    let cases: [Case]
    let sticker: [String: Sticker]
    /// OLL, PLL: the start and the pictures seen from above, with the top layer's sides around.
    let top: Bool

    private enum Keys: String, CodingKey { case cases, sticker, top }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        cases = try c.decode([Case].self, forKey: .cases)
        sticker = try c.decode([String: Sticker].self, forKey: .sticker)
        top = try c.decodeIfPresent(Bool.self, forKey: .top) ?? false
    }

    private init() {
        cases = []
        sticker = [:]
        top = false
    }

    static func load(_ name: String) -> CFOPData { bundledJSON(name) ?? CFOPData() }
}

/// What a CFOP step brings to the shared trainer (`CaseTrainerScreen`): its data and its own texts, in the app's
/// language (the data's are Vietnamese). Each step is in its own folder (Cross/, F2L/, OLL/, PLL/).
protocol CFOPStep {
    var data: CFOPData { get }
    /// The screen's title.
    var title: String { get }
    var lead: String { get }
    /// "Cách cầm khối và đọc hình": paragraphs (markdown).
    var guide: [String] { get }
    var groups: [String] { get }
    /// Under the moves once the last one is done.
    var done: String { get }
    var catalogLead: String { get }
    /// "Tất cả 41 thế" in the group filter.
    var all: String { get }
    var footer: String { get }
    /// The letters on stickers in the language (F2L's corner G and edge C).
    var letters: [String: String] { get }
    /// In the list and under each picture.
    func label(_ item: CFOPData.Case) -> String
    /// Above the moves.
    func heading(_ item: CFOPData.Case) -> String
    /// A recognition line (Vietnamese) in the language.
    func description(_ vi: String) -> String
}

extension CFOPStep {
    var letters: [String: String] { [:] }
    func label(_ item: CFOPData.Case) -> String { item.name }
    func heading(_ item: CFOPData.Case) -> String { label(item) }

    func group(_ index: Int) -> String {
        groups.indices.contains(index) ? groups[index] : ""
    }
}

/// Texts every step's trainer shares.
enum CFOPText {
    /// How to hold the cube and read the moves, for the steps that use every face (Cross, OLL, PLL; F2L has its own).
    static var movesGuide: [String] {
        [
            String(localized: "Giữ tâm vàng trên, xanh lá trước và cam bên phải. **U, D, R, L, F, B** là trên, dưới, phải, trái, trước, sau. Nhìn thẳng vào mặt được gọi tên. Chữ đơn xoay thuận chiều kim đồng hồ, dấu nháy xoay ngược, số 2 xoay nửa vòng.", bundle: .app),
            String(localized: "**r** và **l** xoay hai lớp cùng phía. **M** xoay lớp giữa theo chiều mặt trái. **x** và **y** xoay cả khối theo chiều R và U. Ô xám không cần đối chiếu. Chọn từng nước để xem hình sau khi xoay.", bundle: .app),
        ]
    }

    /// A move in words: "Xoay mặt phải 90° thuận chiều kim đồng hồ."
    static func say(_ move: String) -> String {
        let turn = switch move.prefix(1) {
        case "U": String(localized: "Xoay mặt trên", bundle: .app)
        case "D": String(localized: "Xoay mặt dưới", bundle: .app)
        case "F": String(localized: "Xoay mặt trước", bundle: .app)
        case "B": String(localized: "Xoay mặt sau", bundle: .app)
        case "R": String(localized: "Xoay mặt phải", bundle: .app)
        case "L": String(localized: "Xoay mặt trái", bundle: .app)
        case "r": String(localized: "Xoay hai lớp phải theo R", bundle: .app)
        case "l": String(localized: "Xoay hai lớp trái theo L", bundle: .app)
        case "M": String(localized: "Xoay lớp giữa theo L", bundle: .app)
        case "x": String(localized: "Xoay cả khối theo R", bundle: .app)
        case "y": String(localized: "Xoay cả khối theo U", bundle: .app)
        default: String(move.prefix(1))
        }
        let angle = if move.hasSuffix("2") {
            String(localized: "180° (nửa vòng).", bundle: .app)
        } else if move.hasSuffix("'") {
            String(localized: "90° ngược chiều kim đồng hồ.", bundle: .app)
        } else {
            String(localized: "90° thuận chiều kim đồng hồ.", bundle: .app)
        }
        return String(localized: "\(turn) \(angle)", bundle: .app)
    }
}
