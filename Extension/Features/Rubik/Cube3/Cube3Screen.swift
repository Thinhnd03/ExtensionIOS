import SwiftUI

/// Rubik → 3×3: the ways to solve it (CFOP first), each in its own folder (Cube3/CFOP…).
struct Cube3Screen: View {
    var body: some View {
        List {
            Section {
                NavigationLink {
                    CFOPScreen()
                } label: {
                    ToolRow(symbol: "square.stack.3d.up.fill", color: .green, title: "CFOP",
                            text: "Giải theo 4 bước: Cross, F2L, OLL, PLL.")
                }
            } footer: {
                Text("Chọn cách giải để tập.")
            }
        }
        .navigationTitle("Rubik 3×3")
    }
}
