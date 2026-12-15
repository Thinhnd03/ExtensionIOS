import Foundation

/// The ways to solve the 3×3 and their steps (Methods/, written from the website's data by `tools/rubik/export.py`:
/// the same cases, moves and texts as extensions/rubik/3x3/ on the web). Methods.json lists the methods (CFOP first)
/// and their steps; each step is a file of its own (Methods/<Method>/<Method>-<Step>.json), read when it opens.
/// Their texts come in the three languages inside the files (`Localized`), as on the web.
nonisolated struct Cube3Catalog: Decodable, Sendable {
    nonisolated struct Method: Decodable, Identifiable, Sendable {
        let id: String
        let title: Localized
        /// Mới học, Trung cấp…
        let level: Localized
        /// Its steps in a line ("Cross → F2L → OLL → PLL").
        let summary: Localized
        let lead: Localized
        let steps: [Step]
    }

    nonisolated struct Step: Decodable, Identifiable, Sendable {
        let id: String
        /// Its data's file (without .json).
        let file: String
        let count: Int
        let title: Localized
        let text: Localized
    }

    let methods: [Method]

    static let shared: Cube3Catalog = bundledJSON("Methods") ?? Cube3Catalog(methods: [])
}

/// A text in the app's language (Vietnamese, English or Simplified Chinese; Vietnamese when missing).
nonisolated struct Localized: Decodable, Sendable {
    let values: [String: String]

    init(from decoder: Decoder) throws {
        values = try decoder.singleValueContainer().decode([String: String].self)
    }

    var text: String { values[Localized.language] ?? values["vi"] ?? "" }

    /// The app's language: its strings' language (vi, en or zh-Hans).
    static var language: String {
        let code = Bundle.main.preferredLocalizations.first ?? "vi"
        return code.hasPrefix("zh") ? "zh" : code.hasPrefix("en") ? "en" : "vi"
    }
}

/// One step's cases and texts (Methods/<Method>/<Method>-<Step>.json).
nonisolated struct Cube3Step: Decodable, Sendable {
    nonisolated struct Case: Decodable, Identifiable, Sendable {
        let id: Int
        /// Its name (Vietnamese, translated by `Texts.names`; "" when the step numbers its cases).
        let name: String
        let group: Int
        /// The moves in groups ("U", "R U' R'").
        let chunks: [String]
        let setup: String
        /// How to recognise it: Vietnamese, translated by `Texts.descs`.
        let desc: [String]
        /// The cube at the start, then after each move (54 letters).
        let st: [String]
        /// What is solved at the end (Vietnamese, translated by `Texts.dones`; else the step's `Texts.done`).
        let done: String?

        var moves: [String] { chunks.flatMap { $0.split(separator: " ").map(String.init) } }

        init(id: Int, name: String, group: Int, chunks: [String], setup: String, desc: [String], st: [String],
             done: String?) {
            self.id = id
            self.name = name
            self.group = group
            self.chunks = chunks
            self.setup = setup
            self.desc = desc
            self.st = st
            self.done = done
        }

        private enum Keys: String, CodingKey { case id, name, group, chunks, setup, desc, st, done }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Keys.self)
            id = try c.decode(Int.self, forKey: .id)
            name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
            group = try c.decode(Int.self, forKey: .group)
            chunks = try c.decode([String].self, forKey: .chunks)
            setup = try c.decode(String.self, forKey: .setup)
            desc = try c.decode([String].self, forKey: .desc)
            st = try c.decode([String].self, forKey: .st)
            done = try c.decodeIfPresent(String.self, forKey: .done)
        }
    }

    /// A step's own texts in one language.
    nonisolated struct Texts: Decodable, Sendable {
        let title: String
        let lead: String
        /// "Cách cầm khối và đọc hình": paragraphs (markdown).
        let guide: [String]
        /// In the list and under each picture: {n} the number (01…), {name} the case's name.
        let caseOption: String
        /// Above the moves: {n}, {name}.
        let name: String
        let done: String
        let catalogLead: String
        /// "Tất cả 41 thế" in the group filter.
        let all: String
        /// The letters on stickers in the language (F2L's corner G and edge C).
        let labels: [String: String]
        let groups: [String]
        let descs: [String: String]
        let names: [String: String]
        /// The cases' own `done` lines (Vietnamese → the language; empty in Vietnamese).
        let dones: [String: String]?
    }

    /// ZZ's EOLine: the edges to pick, every edge orientation's solution (by the picked edges' bits), the solved
    /// state and each move's sticker cycle, to build a case from the edges the solver sees.
    nonisolated struct EdgeLookup: Decodable, Sendable {
        nonisolated struct Texts: Decodable, Sendable {
            let title: String
            let hint: String
            let lookup: String
            let clear: String
            let odd: String
            let none: String
            let custom: String
            let edges: String
            let done: String
        }

        let edges: [String]
        /// The picked edges as bits (1 << the index in `edges`) → the moves that orient them.
        let table: [String: String]
        let seed: String
        let turns: [String: [Int]]
        let texts: [String: Texts]
    }

    let top: Bool
    /// Another side seen (from below, the left, the back); nil: from above-front-right.
    let view: [Cube3Geometry.Piece]?
    let sticker: [String: Sticker]
    let cases: [Case]
    let texts: [String: Texts]
    let eo: EdgeLookup?

    /// The texts in the app's language.
    var text: Texts? { texts[Localized.language] ?? texts["vi"] }

    static func load(_ file: String) -> Cube3Step? { bundledJSON(file) }
}
