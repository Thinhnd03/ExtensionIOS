import SwiftUI

/// Rubik → 3×3 → CFOP → a step (Cross, F2L, OLL, PLL: its data and texts come from `stepContent`). One case at a time,
/// move by move (the cube after each move, the move said in words), any move picked at once; below, every case as a
/// picture to find the one on the cube, by group.
struct CaseTrainerScreen: View {
    let stepContent: any CFOPStep
    @State private var id: Int
    @State private var step = 0
    @State private var net = false
    @State private var group = -1

    init(_ stepContent: any CFOPStep) {
        self.stepContent = stepContent
        _id = State(initialValue: stepContent.data.cases.first?.id ?? 1)
    }

    private var data: CFOPData { stepContent.data }
    private var current: CFOPData.Case? { data.cases.first { $0.id == id } ?? data.cases.first }
    private var shown: [CFOPData.Case] { group == -1 ? data.cases : data.cases.filter { $0.group == group } }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    Text(verbatim: stepContent.lead)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    guide
                    if let current {
                        practice(current) {
                            withAnimation(.smooth) { scroller.scrollTo("catalog", anchor: .top) }
                        }
                        .id("practice")
                    }
                    catalog { picked in
                        pick(picked)
                        withAnimation(.smooth) { scroller.scrollTo("practice", anchor: .top) }
                    }
                    .id("catalog")
                    Text(verbatim: stepContent.footer)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(Space.l)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
        }
        .navigationTitle(Text(verbatim: stepContent.title))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: step)
    }

    private func pick(_ picked: Int) {
        id = picked
        step = 0
    }

    // ---- how to read ----

    private var guide: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(Array(stepContent.guide.enumerated()), id: \.offset) { _, line in
                    Text((try? AttributedString(markdown: line)) ?? AttributedString(line))
                }
            }
            .font(.subheadline)
            .padding(.top, Space.s)
        } label: {
            Text("Cách cầm khối và đọc hình").font(.headline)
        }
        .rubikCard()
    }

    // ---- one case, move by move ----

    private func practice(_ item: CFOPData.Case, toCatalog: @escaping () -> Void) -> some View {
        let moves = item.moves
        let last = item.st.count - 1
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Picker("Chọn trường hợp", selection: Binding(get: { id }, set: { pick($0) })) {
                    ForEach(data.cases) { c in Text(verbatim: stepContent.label(c)).tag(c.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                Spacer(minLength: 0)
                Button("Bảng hình", systemImage: "square.grid.3x3", action: toCatalog)
                    .font(.subheadline)
            }
            VStack(spacing: Space.s) {
                Text(status(step: step, last: last))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tint)
                CubeDiagram(
                    state: item.st[min(step, last)], stickers: data.sticker, letters: stepContent.letters, net: net,
                    top: data.top && step == 0)
                    .frame(maxHeight: Size.chart)
                Button(net ? "Trở lại hình khối" : "Xem cả 6 mặt") { net.toggle() }
                    .font(.footnote)
                    .buttonStyle(.glass)
            }
            .frame(maxWidth: .infinity)
            .padding(Space.m)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: Radius.inner(Radius.card, padding: Space.row)))

            VStack(alignment: .leading, spacing: Space.xs) {
                Text(verbatim: stepContent.group(item.group).uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tint)
                Text(verbatim: stepContent.heading(item)).font(.title2.bold())
                ForEach(item.desc, id: \.self) { line in
                    Text(verbatim: stepContent.description(line)).font(.subheadline)
                }
            }

            VStack(alignment: .leading, spacing: Space.s) {
                Text("CÔNG THỨC").font(.caption.weight(.bold)).foregroundStyle(.tint)
                FlowLayout(spacing: Space.s) {
                    ForEach(Array(chunks(item).enumerated()), id: \.offset) { _, chunk in
                        HStack(spacing: Space.xxs) {
                            ForEach(chunk, id: \.number) { move in
                                Button { step = move.number } label: {
                                    Text(verbatim: move.name)
                                        .font(.body.monospaced().weight(.bold))
                                        .foregroundStyle(
                                            move.number == step ? AnyShapeStyle(.white)
                                                : move.number < step ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                                        .padding(.horizontal, Space.s)
                                        .padding(.vertical, Space.xs)
                                        .background(
                                            move.number == step ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear),
                                            in: .rect(cornerRadius: Space.xs))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Sau nước \(move.number): \(move.name)"))
                            }
                        }
                        .padding(Space.xxs)
                        .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: Space.s))
                    }
                }
                Text(instruction(moves: moves, last: last))
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }

            GlassEffectContainer(spacing: Space.s) {
                HStack(spacing: Space.s) {
                    Button("Lùi", systemImage: "chevron.backward") { step = max(0, step - 1) }
                        .buttonStyle(.glass)
                        .disabled(step == 0)
                    Button("Tiếp", systemImage: "chevron.forward") { step = min(last, step + 1) }
                        .buttonStyle(.glassProminent)
                        .disabled(step == last)
                    Button("Về đầu", systemImage: "arrow.counterclockwise") { step = 0 }
                        .buttonStyle(.glass)
                        .disabled(step == 0)
                }
                .labelStyle(.titleAndIcon)
            }
            Text("Chọn một nước trong công thức để xem ngay kết quả sau nước đó.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            DisclosureGroup {
                Text(verbatim: item.setup)
                    .font(.body.monospaced().weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.xs)
                    .textSelection(.enabled)
            } label: {
                Text("Tạo thế này từ khối đã giải").font(.subheadline.weight(.semibold))
            }
        }
        .rubikCard()
    }

    // ---- every case as a picture ----

    private func catalog(open: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("Tìm thế trên khối của bạn").font(.title3.bold())
            Text(verbatim: stepContent.catalogLead)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker("Lọc nhóm", selection: $group) {
                Text(verbatim: stepContent.all).tag(-1)
                ForEach(Array(stepContent.groups.enumerated()), id: \.offset) { index, name in
                    Text(verbatim: name).tag(index)
                }
            }
            .pickerStyle(.menu)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.chart / 2.4), spacing: Space.s)], spacing: Space.s) {
                ForEach(shown) { item in
                    Button { open(item.id) } label: {
                        VStack(spacing: Space.xxs) {
                            CubeDiagram(
                                state: item.st[0], stickers: data.sticker, letters: stepContent.letters, top: data.top)
                            Text(verbatim: stepContent.label(item)).font(.caption.weight(.semibold))
                        }
                        .padding(Space.s)
                        .frame(maxWidth: .infinity)
                        .background(
                            item.id == id ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(Color(.tertiarySystemFill)),
                            in: .rect(cornerRadius: Radius.inner(Radius.card, padding: Space.row)))
                        .overlay {
                            if item.id == id {
                                RoundedRectangle(cornerRadius: Radius.inner(Radius.card, padding: Space.row))
                                    .strokeBorder(.tint, lineWidth: 2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Luyện \(stepContent.label(item))"))
                }
            }
        }
        .rubikCard()
    }

    // ---- words ----

    private func status(step: Int, last: Int) -> String {
        if step == 0 { return String(localized: "HÌNH BẮT ĐẦU", bundle: .app) }
        if step >= last { return String(localized: "ĐÃ GIẢI XONG", bundle: .app) }
        return String(localized: "SAU NƯỚC \(step) / \(last)", bundle: .app)
    }

    private func instruction(moves: [String], last: Int) -> String {
        guard step < last, step < moves.count else { return stepContent.done }
        let move = moves[step]
        return String(localized: "Nước tiếp theo là \(move). \(CFOPText.say(move))", bundle: .app)
    }

    private struct Move {
        let name: String
        let number: Int
    }

    /// The moves in their groups, each with its number (1…).
    private func chunks(_ item: CFOPData.Case) -> [[Move]] {
        var number = 0
        return item.chunks.map { chunk in
            chunk.split(separator: " ").map { name in
                number += 1
                return Move(name: String(name), number: number)
            }
        }
    }
}
