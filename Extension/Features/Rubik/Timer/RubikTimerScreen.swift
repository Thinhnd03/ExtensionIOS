import SwiftUI

/// Rubik → Bấm giờ giải (beside the cubes): hold the timer area for 0.5 s and let go to start, touch it to stop (Space on a
/// keyboard does the same); the solves of this visit, each deletable, their average (one fastest and one slowest left
/// out if ticked), and a reset.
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
            .frame(maxWidth: Width.page)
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
        // the screen stays on while a solve runs (it would dim and lock in the middle of a long one)
        .onChange(of: clock.state) { _, state in
            UIApplication.shared.isIdleTimerDisabled = state == .running
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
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
                    .foregroundStyle(timeColor)
            }
            Text(hint)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 350)
        .padding(Space.row)
        .background(
            clock.state == .armed ? Color.accentColor.opacity(0.15) : Color(.secondarySystemGroupedBackground),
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
        case .armed: "Thả ra để bắt đầu"
        case .holding: "Giữ đủ 0,5 giây…"
        case .stopped: "Giữ tay trên ô này ít nhất 0,5 giây, thả ra để bắt đầu"
        }
    }

    /// Red while the hold is too short, the accent once letting go would start.
    private var timeColor: Color {
        switch clock.state {
        case .holding: .red
        case .armed: .accentColor
        case .stopped, .running: .primary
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: Space.xs) {
                    ForEach(Array(clock.solves.enumerated()), id: \.offset) { index, time in
                        HStack(spacing: Space.xs) {
                            Text(verbatim: "\(index + 1). \(SolveClock.format(time))")
                                .font(.body.monospaced())
                            Button("Xoá lượt", systemImage: "xmark.circle.fill", role: .destructive) {
                                withAnimation(.smooth) { clock.remove(at: index) }
                            }
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                            .frame(minWidth: Size.control, minHeight: Size.control)
                            .contentShape(.rect)
                        }
                    }
                }
                // the first and the last row sit on the card's own padding, not on their buttons' 44 pt targets
                .padding(.vertical, -Space.m)
            }
        }
        .rubikCard()
    }
}
