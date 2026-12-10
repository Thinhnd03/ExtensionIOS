import SwiftUI

/// Rubik → 3×3 → F2L: the 41 cases. One case at a time, move by move (the cube after each move, the move said in
/// words), any move picked at once; below, every case as a picture to find the one on the cube, by group.
struct F2LScreen: View {
    @State private var id = 1
    @State private var step = 0
    @State private var net = false
    @State private var group = -1
    private let data = F2LData.shared

    private var current: F2LData.Case? { data.cases.first { $0.id == id } ?? data.cases.first }
    private var shown: [F2LData.Case] { group == -1 ? data.cases : data.cases.filter { $0.group == group } }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.l) {
                    Text("Ghép một góc trắng với cạnh tầng giữa cùng màu. Đưa cả cặp vào khe giữa hai tâm tương ứng, rồi lặp lại cho ba khe còn lại.")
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
                    Text("Đánh số theo SpeedCubeDB. Mỗi trường hợp có một cách giải dùng các mặt U, R, F. Nếu bảng khác dùng số khác, đối chiếu vị trí và hướng của hai viên.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(Space.l)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
        }
        .navigationTitle("41 thế F2L")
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
                Text("Làm dấu cộng trắng ở đáy, khớp bốn cạnh với bốn tâm bên. Trong hình, tâm vàng ở trên, xanh lá ở trước, cam bên phải. Khe đích ở trước–phải.")
                Text("**G** là góc trắng–xanh lá–cam. **C** là cạnh xanh lá–cam. Các ô xám có thể là màu bất kỳ. Đổi sang cặp màu khác bằng cách đưa khe tương ứng về trước–phải và so màu theo hai tâm mới.")
                Text("**U** là mặt trên, **R** là mặt phải, **F** là mặt trước. Nhìn thẳng vào mặt đang xoay. Chữ đứng một mình là 90° thuận chiều kim đồng hồ, dấu **'** là ngược chiều, số **2** là 180°. Khoảng trống giữa các cụm chỉ để dễ đọc.")
                Text("Nếu một viên mắc ở khe khác, đưa khe đó về trước–phải, thử **R U R'** để lấy viên ra tầng trên. Sau đó đưa khe đích về trước–phải rồi đối chiếu lại hình. Với viên cạnh ở tầng giữa của khe đó, ba nước này cũng đưa cạnh ra ngoài.")
            }
            .font(.subheadline)
            .padding(.top, Space.s)
        } label: {
            Text("Cách cầm khối và đọc hình").font(.headline)
        }
        .card()
    }

    // ---- one case, move by move ----

    private func practice(_ item: F2LData.Case, toCatalog: @escaping () -> Void) -> some View {
        let moves = item.moves
        let last = item.st.count - 1
        return VStack(alignment: .leading, spacing: Space.m) {
            HStack {
                Picker("Chọn trường hợp", selection: Binding(get: { id }, set: { pick($0) })) {
                    ForEach(data.cases) { c in Text("Thế \(number(c.id))").tag(c.id) }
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
                    state: item.st[min(step, last)], stickers: data.sticker, letters: F2LText.letters, net: net)
                    .frame(maxHeight: Size.chart)
                Button(net ? "Trở lại hình khối" : "Xem cả 6 mặt") { net.toggle() }
                    .font(.footnote)
                    .buttonStyle(.glass)
            }
            .frame(maxWidth: .infinity)
            .padding(Space.m)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: Radius.inner(Radius.card, padding: Space.row)))

            VStack(alignment: .leading, spacing: Space.xs) {
                Text(verbatim: F2LText.group(item.group).uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tint)
                Text("Trường hợp \(number(item.id))").font(.title2.bold())
                ForEach(item.desc, id: \.self) { line in
                    Text(verbatim: F2LText.description(line)).font(.subheadline)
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
        .card()
    }

    // ---- every case as a picture ----

    private func catalog(open: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: Space.m) {
            Text("Tìm thế trên khối của bạn").font(.title3.bold())
            Text("Đặt khe cần giải ở trước–phải. So vị trí góc, hướng ô trắng và màu ô mặt trên của cạnh. Chọn hình trùng để tập.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker("Lọc nhóm", selection: $group) {
                Text("Tất cả 41 thế").tag(-1)
                ForEach(Array(F2LText.groups.enumerated()), id: \.offset) { index, name in
                    Text(verbatim: name).tag(index)
                }
            }
            .pickerStyle(.menu)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.chart / 2.4), spacing: Space.s)], spacing: Space.s) {
                ForEach(shown) { item in
                    Button { open(item.id) } label: {
                        VStack(spacing: Space.xxs) {
                            CubeDiagram(state: item.st[0], stickers: data.sticker, letters: F2LText.letters)
                            Text("Thế \(number(item.id))").font(.caption.weight(.semibold))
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
                    .accessibilityLabel(Text("Luyện trường hợp \(number(item.id))"))
                }
            }
        }
        .card()
    }

    // ---- words ----

    private func number(_ id: Int) -> String {
        id < 10 ? "0\(id)" : "\(id)"
    }

    private func status(step: Int, last: Int) -> String {
        if step == 0 { return String(localized: "HÌNH BẮT ĐẦU", bundle: .app) }
        if step >= last { return String(localized: "ĐÃ GIẢI XONG", bundle: .app) }
        return String(localized: "SAU NƯỚC \(step) / \(last)", bundle: .app)
    }

    private func instruction(moves: [String], last: Int) -> String {
        guard step < last, step < moves.count else {
            return String(localized: "Cặp đã vào khe. Hai màu bên khớp tâm xanh lá và tâm cam.", bundle: .app)
        }
        let move = moves[step]
        return String(localized: "Nước tiếp theo là \(move). \(F2LText.say(move))", bundle: .app)
    }

    private struct Move {
        let name: String
        let number: Int
    }

    /// The moves in their groups, each with its number (1…).
    private func chunks(_ item: F2LData.Case) -> [[Move]] {
        var number = 0
        return item.chunks.map { chunk in
            chunk.split(separator: " ").map { name in
                number += 1
                return Move(name: String(name), number: number)
            }
        }
    }
}

extension View {
    /// A block of a screen on its rounded card (grouped background), its content `Space.row` from the edges.
    fileprivate func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.row)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
    }
}
