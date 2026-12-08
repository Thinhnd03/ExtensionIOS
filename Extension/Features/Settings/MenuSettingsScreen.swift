import SwiftUI

/// Cài đặt → Menu: which items the tab bar shows and in what order; tools (TikTok) can be put there by themselves.
/// Settings is always on it, last. Like Control Center's editor: red minus to take off, green plus to put on, drag
/// to reorder.
struct MenuSettingsScreen: View {
    @AppStorage(MenuLayout.key) private var stored = MenuLayout.standard
    @State private var changed = 0
    /// Always editing (drag handles shown), set again after an item is put on or taken off: a row added to a list
    /// already in edit mode came without its drag handle.
    @State private var editMode = EditMode.active

    private var layout: MenuLayout { MenuLayout(stored) }

    var body: some View {
        List {
            Section {
                MenuPreview(items: layout.items)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: Space.s, leading: 0, bottom: Space.s, trailing: 0))
            }

            Section {
                ForEach(layout.movable) { item in
                    row(item) {
                        Button { hide(item) } label: {
                            Image(systemName: "minus.circle.fill").font(.title2).foregroundStyle(.white, .red)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Bỏ khỏi menu"))
                    }
                }
                .onMove(perform: move)
                row(.settings) {
                    Image(systemName: "lock.fill").font(.body).foregroundStyle(.tertiary)
                        .frame(width: 28)
                        .accessibilityLabel(Text("Luôn hiện"))
                }
                .moveDisabled(true)
            } header: {
                Text("Trên menu")
            } footer: {
                Text("Kéo để đổi thứ tự. Tối đa \(MenuLayout.limit) mục; Cài đặt luôn hiện và nằm cuối.")
            }

            if !layout.hidden.isEmpty {
                Section {
                    ForEach(layout.hidden) { item in
                        row(item) {
                            Button { show(item) } label: {
                                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.white, .green)
                            }
                            .buttonStyle(.plain)
                            .disabled(layout.isFull)
                            .opacity(layout.isFull ? 0.4 : 1)
                            .accessibilityLabel(Text("Thêm vào menu"))
                        }
                    }
                } header: {
                    Text("Có thể thêm")
                } footer: {
                    if layout.isFull { Text("Menu đã đủ \(MenuLayout.limit) mục: bỏ bớt một mục để thêm.") }
                }
            }

            Section {
                Button("Khôi phục mặc định") { save(MenuLayout(MenuLayout.standard).items) }
                    .disabled(stored == MenuLayout.standard)
            }
        }
        .environment(\.editMode, $editMode)
        // the list made again (every row with its handle) when the items on the menu change, not when only moved
        .id(layout.movable.map(\.rawValue).sorted().joined(separator: ","))
        .onChange(of: layout.movable.count) {
            editMode = .inactive
            Task { editMode = .active }
        }
        .navigationTitle("Menu")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.smooth, value: stored)
        .sensoryFeedback(.selection, trigger: changed)
    }

    private func row(_ item: MenuItem, @ViewBuilder accessory: () -> some View) -> some View {
        HStack(spacing: Space.m) {
            accessory()
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(item.color.gradient, in: .rect(cornerRadius: Radius.tile(29), style: .continuous))
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(item.title)
                if item.isTool { Text("Tiện ích").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    // ---- changes (Settings stays last) ----

    private func save(_ items: [MenuItem]) {
        stored = (items.filter { $0 != .settings } + [.settings]).map(\.rawValue).joined(separator: ",")
        changed += 1
    }

    private func hide(_ item: MenuItem) { save(layout.items.filter { $0 != item }) }

    private func show(_ item: MenuItem) {
        guard !layout.isFull else { return }
        save(layout.movable + [item])
    }

    private func move(from: IndexSet, to: Int) {
        var list = layout.movable
        list.move(fromOffsets: from, toOffset: to)
        save(list)
    }
}

/// The tab bar as it will look: its items in a glass capsule.
private struct MenuPreview: View {
    let items: [MenuItem]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                VStack(spacing: Space.xxs) {
                    Image(systemName: item.symbol).font(.system(size: 18, weight: .medium))
                    Text(item.title).font(.system(size: 10, weight: .medium)).lineLimit(1)
                }
                .foregroundStyle(item == items.first ? Color.accentColor : .primary)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, Space.s)
        .padding(.horizontal, Space.s)
        .frame(minHeight: 56)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Space.l)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Xem trước menu"))
    }
}
