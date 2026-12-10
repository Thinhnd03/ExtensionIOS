import SwiftUI

/// Rubik → Bấm giờ giải: hold the timer area and let go to start, touch it to stop (Space on a keyboard does the same);
/// the solves of this visit, their average (one fastest and one slowest left out if ticked), and a reset.
struct RubikTimerScreen: View {
    @State private var clock = SolveClock()
    @State private var trim = false
    @GestureState private var touching = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                timerArea
                summary
                solves
            }
            .padding(Space.l)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Bấm giờ giải")
        .navigationBarTitleDisplayMode(.inline)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.space, phases: [.down, .up]) { key in
            if key.phase == .down { clock.press() } else { clock.release() }
            return .handled
        }
        .onAppear { focused = true }
        .onChange(of: touching) { _, down in
            if down { clock.press() } else { clock.release() }
        }
    }

    // ---- the clock ----

    private var timerArea: some View {
        VStack(spacing: Space.s) {
            TimelineView(.animation(paused: clock.state != .running)) { context in
                Text(verbatim: SolveClock.format(clock.time(at: context.date)))
                    .font(.system(size: 64, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(clock.state == .holding ? Color.accentColor : .primary)
            }
            Text(hint)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .padding(Space.row)
        .background(
            clock.state == .holding ? Color.accentColor.opacity(0.15) : Color(.secondarySystemGroupedBackground),
            in: .rect(cornerRadius: Radius.card, style: .continuous)
        )
        .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .gesture(DragGesture(minimumDistance: 0).updating($touching) { _, down, _ in down = true })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var hint: LocalizedStringKey {
        switch clock.state {
        case .running: "Chạm để dừng"
        case .holding: "Thả ra để bắt đầu"
        case .stopped: "Giữ tay trên ô này, thả ra để bắt đầu"
        }
    }

    // ---- the average and the reset ----

    private var summary: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.xs) {
                Text("Trung bình:")
                if trim && clock.solves.count < 3 {
                    Text("Cần ít nhất 3 lượt").bold()
                } else {
                    Text(verbatim: clock.average(trim: trim).map(SolveClock.format) ?? "—")
                        .font(.body.monospaced().bold())
                }
            }
            Toggle("Bỏ 1 lượt nhanh nhất và 1 lượt chậm nhất", isOn: $trim)
            Button("Reset các lượt", role: .destructive) { clock.reset() }
                .buttonStyle(.glass)
        }
        .rubikCard()
    }

    // ---- the solves ----

    private var solves: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("CÁC LƯỢT")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            if clock.solves.isEmpty {
                Text("Chưa có lượt nào.")
                    .foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: Space.s) {
                    ForEach(Array(clock.solves.enumerated()), id: \.offset) { index, time in
                        Text(verbatim: "\(index + 1). \(SolveClock.format(time))")
                            .font(.body.monospaced())
                    }
                }
            }
        }
        .rubikCard()
    }
}
