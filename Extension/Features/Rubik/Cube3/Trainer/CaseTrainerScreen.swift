import SwiftUI

/// Rubik → 3×3 → a method → a step: its cases (`Cube3Step`, read from its file when the screen opens). One case at a
/// time, move by move (the cube after each move, the move said in words), any move picked at once; below, every case
/// as a picture by group: a picture opens that case in a sheet (its own moves, as above), "Tập ở trên" picks it above.
/// ZZ's EOLine also builds a case from the edges the solver sees wrong (`EdgeLookupCard`).
struct CaseTrainerScreen: View {
    let file: String
    /// The method's name, above the lead.
    let method: String
    @State private var data: Cube3Step?
    @State private var id = 0
    @State private var group = -1
    /// The case opened from its picture.
    @State private var opened: Cube3Step.Case?
    /// ZZ's EOLine: the case built from the edges picked.
    @State private var custom: Cube3Step.Case?

    var body: some View {
        Group {
            if let data, let text = data.text {
                content(data, text)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Text(verbatim: data?.text?.title ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard data == nil else { return }
            let file = file
            let loaded = await Task.detached(priority: .userInitiated) { Cube3Step.load(file) }.value
            data = loaded
            id = loaded?.cases.first?.id ?? 0
        }
    }

    private func cases(_ data: Cube3Step) -> [Cube3Step.Case] {
        data.cases + (custom.map { [$0] } ?? [])
    }

    private func groups(_ data: Cube3Step, _ text: Cube3Step.Texts) -> [String] {
        text.groups + (custom != nil ? [data.eo?.texts[Localized.language]?.title ?? ""] : [])
    }

    private func content(_ data: Cube3Step, _ text: Cube3Step.Texts) -> some View {
        let all = cases(data)
        let current = all.first { $0.id == id } ?? all.first
        let groups = groups(data, text)
        return ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Text(verbatim: "RUBIK 3×3 / \(method)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.tint)
                        Text(verbatim: text.lead)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    guide(text)
                    if let lookup = data.eo {
                        EdgeLookupCard(lookup: lookup, nextID: data.cases.count + 1, group: text.groups.count) { built in
                            custom = built
                            id = built.id
                            group = -1
                            withAnimation(.smooth) { scroller.scrollTo("practice", anchor: .top) }
                        }
                    }
                    if let current {
                        practice(data, text, current, all: all, groups: groups) {
                            withAnimation(.smooth) { scroller.scrollTo("catalog", anchor: .top) }
                        }
                        .id("practice")
                    }
                    catalog(data, text, all: all, groups: groups) { picked in
                        id = picked
                        withAnimation(.smooth) { scroller.scrollTo("practice", anchor: .top) }
                    }
                    .id("catalog")
                }
                .padding(Space.l)
                .frame(maxWidth: Width.page)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $opened) { item in
            NavigationStack {
                ScrollView {
                    CaseLesson(data: data, text: text, item: item, groups: groups)
                        .rubikCard()
                        .padding(Space.l)
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle(Text(verbatim: caseLabel(text.caseOption, item, text)))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Đóng", systemImage: "xmark") { opened = nil }
                    }
                }
            }
        }
    }

    // ---- how to read ----

    private func guide(_ text: Cube3Step.Texts) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(Array(text.guide.enumerated()), id: \.offset) { _, line in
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

    // ---- the case picked, move by move ----

    private func practice(
        _ data: Cube3Step, _ text: Cube3Step.Texts, _ item: Cube3Step.Case, all: [Cube3Step.Case], groups: [String],
        toCatalog: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            HStack(spacing: Space.s) {
                Picker("Chọn trường hợp", selection: $id) {
                    ForEach(all) { c in Text(verbatim: caseLabel(text.caseOption, c, text)).tag(c.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                Spacer(minLength: 0)
                Button("Bảng hình", systemImage: "square.grid.3x3", action: toCatalog)
                    .font(.subheadline)
            }
            CaseLesson(data: data, text: text, item: item, groups: groups)
                .id(item.id)
        }
        .rubikCard()
    }

    // ---- every case as a picture ----

    private func catalog(
        _ data: Cube3Step, _ text: Cube3Step.Texts, all: [Cube3Step.Case], groups: [String],
        practise: @escaping (Int) -> Void
    ) -> some View {
        let shown = group == -1 ? all : all.filter { $0.group == group }
        return VStack(alignment: .leading, spacing: Space.m) {
            Text("Tìm thế trên khối của bạn").font(.title3.bold())
            Text(verbatim: text.catalogLead)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker("Lọc nhóm", selection: $group) {
                Text(verbatim: text.all).tag(-1)
                ForEach(Array(groups.enumerated()), id: \.offset) { index, name in
                    Text(verbatim: name).tag(index)
                }
            }
            .pickerStyle(.menu)
            Text("Chạm một hình để xem cách giải. Giữ để tập thế đó ở trên.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.chart / 2.4), spacing: Space.s)], spacing: Space.s) {
                ForEach(shown) { item in
                    tile(data, text, item, practise: practise)
                }
            }
        }
        .rubikCard()
    }

    private func tile(
        _ data: Cube3Step, _ text: Cube3Step.Texts, _ item: Cube3Step.Case, practise: @escaping (Int) -> Void
    ) -> some View {
        let name = caseLabel(text.caseOption, item, text)
        let shape = RoundedRectangle(cornerRadius: Radius.inner(Radius.card, padding: Space.row))
        return Button { opened = item } label: {
            VStack(spacing: Space.xxs) {
                CubeDiagram(state: item.st[0], stickers: data.sticker, letters: text.labels, top: data.top, view: data.view)
                Text(verbatim: name)
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(Space.s)
            .frame(maxWidth: .infinity)
            .background(item.id == id ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(Color(.tertiarySystemFill)), in: shape)
            .overlay {
                if item.id == id { shape.strokeBorder(.tint, lineWidth: 2) }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Tập ở trên", systemImage: "arrow.up.to.line") { practise(item.id) }
        }
        .accessibilityLabel(Text("Luyện \(name)"))
        .accessibilityAction(named: Text("Tập ở trên")) { practise(item.id) }
    }
}

/// A case's label from a text with {n} (its number, 01…) and {name} (its name in the app's language).
func caseLabel(_ template: String, _ item: Cube3Step.Case, _ text: Cube3Step.Texts) -> String {
    let number = item.id < 10 ? "0\(item.id)" : "\(item.id)"
    return template
        .replacingOccurrences(of: "{n}", with: number)
        .replacingOccurrences(of: "{name}", with: text.names[item.name] ?? item.name)
}

/// One case, move by move: the cube after the move reached (or its six faces), its group, name and how to recognise
/// it, its moves (any one picked at once), the next move in words, Lùi / Tiếp / Về đầu, how to make it.
private struct CaseLesson: View {
    let data: Cube3Step
    let text: Cube3Step.Texts
    let item: Cube3Step.Case
    let groups: [String]
    @State private var step = 0
    @State private var net = false

    var body: some View {
        let moves = item.moves
        let last = item.st.count - 1
        VStack(alignment: .leading, spacing: Space.m) {
            VStack(spacing: Space.s) {
                Text(status(last: last))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tint)
                CubeDiagram(
                    state: item.st[min(step, last)], stickers: data.sticker, letters: text.labels, net: net,
                    top: data.top && step == 0, view: data.view)
                    .frame(maxHeight: Size.chart)
                Button(net ? "Trở lại hình khối" : "Xem cả 6 mặt") { net.toggle() }
                    .font(.footnote)
                    .buttonStyle(.glass)
            }
            .frame(maxWidth: .infinity)
            .padding(Space.m)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: Radius.inner(Radius.card, padding: Space.row)))

            VStack(alignment: .leading, spacing: Space.xs) {
                if groups.indices.contains(item.group) {
                    Text(verbatim: groups[item.group].uppercased())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tint)
                }
                Text(verbatim: caseLabel(text.name, item, text)).font(.title2.bold())
                ForEach(item.desc, id: \.self) { line in
                    Text(verbatim: text.descs[line] ?? line).font(.subheadline)
                }
            }

            VStack(alignment: .leading, spacing: Space.s) {
                Text("CÔNG THỨC").font(.caption.weight(.bold)).foregroundStyle(.tint)
                FlowLayout(spacing: Space.s) {
                    ForEach(Array(chunks.enumerated()), id: \.offset) { _, chunk in
                        HStack(spacing: Space.xxs) {
                            ForEach(chunk, id: \.number) { move in
                                moveButton(move)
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
        .sensoryFeedback(.selection, trigger: step)
    }

    private func moveButton(_ move: Move) -> some View {
        Button { step = move.number } label: {
            Text(verbatim: move.name)
                .font(.body.monospaced().weight(.bold))
                .foregroundStyle(
                    move.number == step ? AnyShapeStyle(.white)
                        : move.number < step ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                .padding(.horizontal, Space.s)
                .padding(.vertical, Space.xs)
                .background(
                    move.number == step ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .rect(cornerRadius: Space.xs))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Sau nước \(move.number): \(move.name)"))
    }

    private func status(last: Int) -> String {
        if step == 0 { return String(localized: "HÌNH BẮT ĐẦU", bundle: .app) }
        if step >= last { return String(localized: "ĐÃ GIẢI XONG", bundle: .app) }
        return String(localized: "SAU NƯỚC \(step) / \(last)", bundle: .app)
    }

    private func instruction(moves: [String], last: Int) -> String {
        guard step < last, step < moves.count else {
            // the case's own words (translated when the step has them; a case built here is already in the language),
            // else the step's
            guard let done = item.done else { return text.done }
            if let translated = text.dones?[done] { return translated }
            return Localized.language == "vi" || item.id > data.cases.count ? done : text.done
        }
        let move = moves[step]
        return String(localized: "Nước tiếp theo là \(move). \(MoveWords.say(move))", bundle: .app)
    }

    private struct Move {
        let name: String
        let number: Int
    }

    /// The moves in their groups, each with its number (1…).
    private var chunks: [[Move]] {
        var number = 0
        return item.chunks.map { chunk in
            chunk.split(separator: " ").map { name in
                number += 1
                return Move(name: String(name), number: number)
            }
        }
    }
}

/// Each move said in words.
enum MoveWords {
    /// "Xoay mặt phải 90° thuận chiều kim đồng hồ."
    static func say(_ move: String) -> String {
        let turn = switch move.prefix(1) {
        case "U": String(localized: "Xoay mặt trên", bundle: .app)
        case "D": String(localized: "Xoay mặt dưới", bundle: .app)
        case "F": String(localized: "Xoay mặt trước", bundle: .app)
        case "B": String(localized: "Xoay mặt sau", bundle: .app)
        case "R": String(localized: "Xoay mặt phải", bundle: .app)
        case "L": String(localized: "Xoay mặt trái", bundle: .app)
        case "r": String(localized: "Xoay hai lớp phải theo R", bundle: .app)
        case "l": String(localized: "Xoay hai lớp trái theo L", bundle: .app)
        case "u": String(localized: "Xoay hai lớp trên theo U", bundle: .app)
        case "M": String(localized: "Xoay lớp giữa theo L", bundle: .app)
        case "x": String(localized: "Xoay cả khối theo R", bundle: .app)
        case "y": String(localized: "Xoay cả khối theo U", bundle: .app)
        default: String(move.prefix(1))
        }
        let angle = if move.hasSuffix("2") {
            String(localized: "180° (nửa vòng).", bundle: .app)
        } else if move.hasSuffix("'") {
            String(localized: "90° ngược chiều kim đồng hồ.", bundle: .app)
        } else {
            String(localized: "90° thuận chiều kim đồng hồ.", bundle: .app)
        }
        return String(localized: "\(turn) \(angle)", bundle: .app)
    }
}
