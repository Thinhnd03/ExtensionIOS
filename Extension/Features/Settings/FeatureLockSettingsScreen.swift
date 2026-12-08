import SwiftUI

/// Cài đặt → Khoá chức năng: which features ask Face ID / the passcode before they show (all off at first). Turning
/// one on or off asks Face ID too, so no one else can take a lock away.
struct FeatureLockSettingsScreen: View {
    var body: some View {
        List {
            Section {
                ForEach(LockedFeature.allCases) { LockRow(feature: $0) }
            } footer: {
                Text("Khi bật, mở chức năng phải qua Face ID hoặc mật mã máy; khoá lại khi app vào nền hoặc về Trang chủ. Bật, tắt cũng cần xác thực.")
            }
        }
        .navigationTitle("Khoá chức năng")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One feature's switch: changed only after Face ID / the passcode said yes.
private struct LockRow: View {
    let feature: LockedFeature
    @AppStorage private var on: Bool
    @State private var busy = false

    init(feature: LockedFeature) {
        self.feature = feature
        _on = AppStorage(wrappedValue: false, feature.key)
    }

    var body: some View {
        Toggle(isOn: Binding(get: { on }, set: change)) {
            SettingRow(symbol: feature.symbol, color: feature.color, title: feature.title)
        }
        .disabled(busy)
    }

    private func change(_ new: Bool) {
        busy = true
        Task {
            if await DeviceLock.unlock(reason: String(localized: "Đổi khoá chức năng", bundle: .app)) { on = new }
            busy = false
        }
    }
}
