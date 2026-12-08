import SwiftUI

/// Items in rows as even as can be (7 → 3 · 2 · 2, 4 → 2 · 2, never a last row of one beside a full one), each row
/// filling the whole width: its items share it equally (they take `maxWidth: .infinity`). As many in a row as fit at
/// *minWidth* each.
struct BalancedRows<Item: Identifiable, Content: View>: View {
    let items: [Item]
    var minWidth: CGFloat = 96
    var spacing: CGFloat = Space.s
    @ViewBuilder let content: (Item) -> Content
    @State private var width: CGFloat = 0

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: spacing) {
                    ForEach(row) { item in content(item) }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// The fewest rows the items need, the items shared out evenly between them (the first rows one more when it
    /// does not divide).
    private var rows: [[Item]] {
        guard !items.isEmpty else { return [] }
        let fit = width > 0 ? max(1, Int((width + spacing) / (minWidth + spacing))) : 3
        let count = (items.count + fit - 1) / fit
        let base = items.count / count
        let extra = items.count % count
        var out: [[Item]] = []
        var start = 0
        for row in 0..<count {
            let size = base + (row < extra ? 1 : 0)
            out.append(Array(items[start..<start + size]))
            start += size
        }
        return out
    }
}
