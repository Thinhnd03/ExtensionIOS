import SwiftUI

/// Line icons scattered over a background, like Telegram's chat wallpapers and the website's sign-in box: one icon per
/// cell of a grid, moved inside its cell, sized, turned and mirrored at random. The random numbers come from a seed,
/// so a pattern looks the same every time it is drawn (a new seed: a new arrangement).
struct IconPattern: View {
    let symbols: [String]
    var seed: UInt32 = 20261202
    /// Icons per row; the rows follow from the height.
    var columns = 5
    var color: Color = .white
    /// Each icon's opacity is picked in this range.
    var opacity: ClosedRange<Double> = 0.12...0.32
    /// Each icon's size, as a part of a cell.
    var size: ClosedRange<Double> = 0.26...0.44
    /// Rows counted from the bottom up: the icons nearest the bottom edge stay the same whatever the height.
    var fromBottom = false

    var body: some View {
        GeometryReader { geo in
            let cell = geo.size.width / CGFloat(max(columns, 1))
            let rows = cell > 0 ? max(1, Int((geo.size.height / cell).rounded(.up))) : 0
            ZStack(alignment: .topLeading) {
                ForEach(place(rows: rows)) { p in
                    Image(systemName: p.symbol)
                        .font(.system(size: p.size * cell, weight: .regular))
                        .foregroundStyle(color.opacity(p.opacity))
                        .scaleEffect(x: p.mirrored ? -1 : 1)
                        .rotationEffect(.degrees(p.rotation))
                        .position(x: p.x * cell, y: fromBottom ? geo.size.height - p.y * cell : p.y * cell)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .drawingGroup() // one picture, not dozens of views redrawn while the screen scrolls
        .clipped()
        .accessibilityHidden(true)
    }

    private struct Placed: Identifiable {
        let id: Int
        let symbol: String
        /// The center, in cells (y from the top, or from the bottom when `fromBottom`).
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let rotation: Double
        let mirrored: Bool
        let opacity: Double
    }

    private func place(rows: Int) -> [Placed] {
        guard !symbols.isEmpty else { return [] }
        var random = Seeded(seed: seed)
        var out: [Placed] = []
        var k = Int(random.next() * Double(symbols.count))
        for r in 0..<rows {
            for c in 0..<columns {
                k = (k + 1 + Int(random.next() * 3)) % symbols.count
                out.append(Placed(
                    id: r * columns + c,
                    symbol: symbols[k],
                    x: CGFloat(c) + 0.5 + CGFloat(random.next() - 0.5) * 0.5,
                    y: CGFloat(r) + 0.5 + CGFloat(random.next() - 0.5) * 0.5,
                    size: size.lowerBound + CGFloat(random.next()) * (size.upperBound - size.lowerBound),
                    rotation: (random.next() - 0.5) * 70,
                    mirrored: random.next() < 0.5,
                    opacity: opacity.lowerBound + random.next() * (opacity.upperBound - opacity.lowerBound)))
            }
        }
        return out
    }
}

/// A small random generator from a seed (mulberry32, as the website's): the same numbers every time.
nonisolated struct Seeded: Sendable {
    private var state: UInt32

    init(seed: UInt32) { state = seed }

    /// 0 ..< 1
    mutating func next() -> Double {
        state = state &+ 0x6D2B_79F5
        var t = state
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }
}
