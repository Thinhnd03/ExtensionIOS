import SwiftUI

/// ZZ → EOLine: the edges the solver sees wrong on their own cube, picked one by one; "Tra EO" builds that case (the
/// moves that orient them, the cube before each move worked back from the solved edges) and opens it above, as on
/// the web. The number of wrong edges is always even.
struct EdgeLookupCard: View {
    let lookup: Cube3Step.EdgeLookup
    /// The built case's number and group: after the step's own.
    let nextID: Int
    let group: Int
    let open: (Cube3Step.Case) -> Void
    @State private var picked: Set<String> = []
    @State private var checked = false

    private var text: Cube3Step.EdgeLookup.Texts? { lookup.texts[Localized.language] ?? lookup.texts["vi"] }

    var body: some View {
        if let text {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(verbatim: text.title).font(.title3.bold())
                Text(verbatim: text.hint).font(.subheadline).foregroundStyle(.secondary)
                FlowLayout(spacing: Space.s) {
                    ForEach(lookup.edges, id: \.self) { edge in
                        if picked.contains(edge) {
                            edgeButton(edge).buttonStyle(.glassProminent).accessibilityAddTraits(.isSelected)
                        } else {
                            edgeButton(edge).buttonStyle(.glass)
                        }
                    }
                }
                HStack(spacing: Space.s) {
                    Button(text.lookup) { find(text) }
                        .buttonStyle(.glassProminent)
                    Button(text.clear) {
                        picked = []
                        checked = false
                    }
                    .buttonStyle(.glass)
                }
                if checked, picked.isEmpty || picked.count % 2 == 1 {
                    Text(verbatim: picked.isEmpty ? text.none : text.odd)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .rubikCard()
        }
    }

    private func edgeButton(_ edge: String) -> some View {
        Button {
            checked = false
            if picked.contains(edge) { picked.remove(edge) } else { picked.insert(edge) }
        } label: {
            Text(verbatim: edge)
                .font(.body.monospaced().weight(.semibold))
                .frame(minWidth: Size.control - Space.s)
        }
    }

    private func find(_ text: Cube3Step.EdgeLookup.Texts) {
        checked = true
        guard !picked.isEmpty, picked.count % 2 == 0 else { return }
        let input = lookup.edges.filter { picked.contains($0) }
        let mask = input.reduce(0) { bits, edge in bits | (1 << (lookup.edges.firstIndex(of: edge) ?? 0)) }
        guard let solution = lookup.table[String(mask)] else { return }
        let moves = solution.split(separator: " ").map(String.init)
        let chunks = stride(from: 0, to: moves.count, by: 4).map { moves[$0 ..< min($0 + 4, moves.count)].joined(separator: " ") }
        // each state worked back from the oriented edges
        let inverse = moves.reversed().map { m in
            String(m.prefix(1)) + (m.count == 1 ? "'" : m.dropFirst().first == "2" ? "2" : "")
        }
        var states = [lookup.seed]
        for move in inverse {
            guard let cycle = lookup.turns[move] else { continue }
            let from = Array(states[0])
            states.insert(String(cycle.map { from[$0] }), at: 0)
        }
        open(Cube3Step.Case(
            id: nextID, name: text.custom, group: group, chunks: chunks, setup: inverse.joined(separator: " "),
            desc: ["\(text.edges) · \(input.joined(separator: ", "))"], st: states, done: text.done))
    }
}
