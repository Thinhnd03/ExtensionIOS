import SwiftUI

/// Rubik as an app of its own (no menu bar): the cubes to learn (3×3 first; 4×4, 5×5 later, each in its own folder
/// next to Cube3), then each cube's parts; the solve timer (Timer/). "Trang chủ" at the top left goes back to Tiện ích, after a question.
struct RubikScreen: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        Cube3Screen()
                    } label: {
                        ToolRow(symbol: "square.grid.3x3.fill", color: .purple, title: "Rubik 3×3",
                                text: "Học giải khối 3×3 theo từng phương pháp, có công thức và hình minh hoạ cho từng nước.")
                    }
                } footer: {
                    Text("Chọn loại khối để học giải.")
                }
                Section {
                    NavigationLink {
                        RubikTimerScreen()
                    } label: {
                        ToolRow(symbol: "stopwatch.fill", color: .orange, title: "Bấm giờ giải",
                                text: "Giữ 0,5 giây rồi thả để bắt đầu, chạm để dừng. Lưu các lượt và tính trung bình.")
                    }
                }
            }
            .navigationTitle("Rubik")
            .homeButton("Thoát Rubik?")
        }
    }
}
