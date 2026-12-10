import SwiftUI

extension View {
    /// A block of a Rubik screen (F2L, the timer…) on its rounded card (grouped background), its content `Space.row`
    /// from the edges.
    func rubikCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.row)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
    }
}
