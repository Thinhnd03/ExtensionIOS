import SwiftUI

/// Rubik → 3×3: the parts of solving it (F2L first; Cross, OLL, PLL… later), each in its own folder (Cube3/F2L…).
struct Cube3Screen: View {
    var body: some View {
        List {
            Section {
                NavigationLink {
                    F2LScreen()
                } label: {
                    ToolRow(symbol: "square.split.bottomrightquarter.fill", color: .green, title: "F2L · 41 thế",
                            text: "Ghép góc trắng với cạnh tầng giữa rồi đưa cả cặp vào khe. Tập từng nước, tra thế theo hình.")
                }
            } footer: {
                Text("Giải theo cách CFOP. Chọn một phần để tập.")
            }
        }
        .navigationTitle("Rubik 3×3")
    }
}
