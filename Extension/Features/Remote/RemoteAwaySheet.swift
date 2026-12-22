import SwiftUI

/// "Điều khiển khi khác mạng": the three steps, once, and what is ready now: Tailscale on this iPhone, and each saved PC.
struct RemoteAwaySheet: View {
    let saved: [SavedPC]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var isOn = Tailscale.isOn

    var body: some View {
        NavigationStack {
            List {
                Section {
                    step(1, "Cài Tailscale trên máy tính và trên iPhone này.")
                    step(2, "Đăng nhập cùng một tài khoản Tailscale trên cả hai.")
                    step(3, "Kết nối một lần khi iPhone và máy tính cùng Wi-Fi.")
                } footer: {
                    Text("Từ đó điều khiển được ở bất cứ đâu, cả khi dùng 4G/5G. Máy tính phải đang bật và không ở chế độ ngủ.")
                }

                Section("iPhone này") {
                    state("Tailscale", ready: isOn, isOn ? "Đang bật" : "Đang tắt")
                    if !isOn {
                        Button("Mở Tailscale trên App Store") { openURL(Tailscale.appStore) }
                    }
                }

                if !saved.isEmpty {
                    Section("Máy tính đã lưu") {
                        ForEach(saved) { pc in
                            state(pc.displayName, ready: pc.worksAway, pc.worksAway ? "Sẵn sàng" : "Chưa sẵn sàng")
                        }
                    }
                }
            }
            .navigationTitle("Điều khiển khi khác mạng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
        .onChange(of: phase) { _, phase in
            // back from Tailscale, maybe turned on there
            if phase == .active { isOn = Tailscale.isOn }
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: Space.m) {
            IconTile(symbol: "", color: .indigo, number: number, size: Size.tile)
                .accessibilityHidden(true)
            Text(text)
        }
    }

    private func state(_ name: String, ready: Bool, _ text: LocalizedStringKey) -> some View {
        LabeledContent {
            Label(text, systemImage: ready ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(ready ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
        } label: {
            Text(verbatim: name)
        }
    }
}
