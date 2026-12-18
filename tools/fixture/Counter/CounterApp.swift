import SwiftUI

/// The test app: a number that goes up by one per tap, kept in UserDefaults, and the app's version.
@main
struct CounterApp: App {
    var body: some Scene {
        WindowGroup { CounterView() }
    }
}

struct CounterView: View {
    @AppStorage("count") private var count = 0
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"

    var body: some View {
        VStack(spacing: 24) {
            Text("Phiên bản \(version)").font(.title2.bold())
            Text("\(count)").font(.system(size: 96, weight: .bold, design: .rounded)).monospacedDigit()
            Button("Tăng") { count += 1 }.buttonStyle(.borderedProminent).controlSize(.large)
            Button("Về 0", role: .destructive) { count = 0 }
        }
        .padding()
    }
}
