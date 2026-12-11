import SwiftUI

/// Rubik → 3×3 → CFOP: its four steps in solving order (Cross, F2L, OLL, PLL), each in its own folder, each opening the
/// shared trainer (`CaseTrainerScreen`) with its data and texts.
struct CFOPScreen: View {
    var body: some View {
        List {
            Section {
                NavigationLink {
                    CaseTrainerScreen(CrossStep())
                } label: {
                    ToolRow(symbol: "plus", color: .gray, title: "Bước 1 · Cross",
                            text: "Làm dấu cộng trắng ở đáy.")
                }
                NavigationLink {
                    CaseTrainerScreen(F2LStep())
                } label: {
                    ToolRow(symbol: "square.split.bottomrightquarter.fill", color: .green, title: "Bước 2 · F2L · 41 thế",
                            text: "Ghép góc trắng với cạnh tầng giữa rồi đưa cả cặp vào khe.")
                }
                NavigationLink {
                    CaseTrainerScreen(OLLStep())
                } label: {
                    ToolRow(symbol: "square.fill", color: .yellow, title: "Bước 3 · OLL · 57 thế",
                            text: "Xoay để cả mặt trên có màu vàng.")
                }
                NavigationLink {
                    CaseTrainerScreen(PLLStep())
                } label: {
                    ToolRow(symbol: "arrow.triangle.swap", color: .blue, title: "Bước 4 · PLL · 21 thế",
                            text: "Hoán đổi các viên tầng trên để hoàn thành khối.")
                }
            } footer: {
                Text("Giải Rubik 3×3 theo 4 bước, làm lần lượt từ trên xuống. Chọn một bước để tập.")
            }
        }
        .navigationTitle("CFOP")
    }
}
