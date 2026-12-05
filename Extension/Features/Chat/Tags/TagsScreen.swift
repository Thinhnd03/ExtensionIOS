import SwiftUI

/// The colors a tag can have (the web's palette).
let tagColors = ["#E5484D", "#F76B15", "#FFC53D", "#30A46C", "#12A594", "#0090FF", "#3E63DD", "#8E4EC6", "#D6409F", "#8B8D98"]

/// The account's tags: add, rename, recolor, delete.
struct TagsScreen: View {
    @Environment(ChatStore.self) private var chat
    @State private var editing: Tag?
    @State private var adding = false
    @State private var error: String?

    var body: some View {
        List {
            if chat.tags.isEmpty, !chat.tagsLoaded {
                HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
            } else if chat.tags.isEmpty {
                Text("Chưa có tag nào. Tag giúp phân loại khách: đã chốt đơn, cần gọi lại…")
                    .foregroundStyle(.secondary)
            }
            ForEach(chat.tags) { t in
                Button { editing = t } label: {
                    HStack {
                        Circle().fill(Color(hex: t.color)).frame(width: Size.dot, height: Size.dot)
                        Text(t.name).foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
                .tint(.primary)
                .swipeActions {
                    Button(role: .destructive) { delete(t) } label: { Label("Xoá", systemImage: "trash") }
                }
            }
        }
        .navigationTitle("Tag")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Label("Thêm tag", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $adding) { TagEditor(tag: nil) }
        .sheet(item: $editing) { t in TagEditor(tag: t) }
        .errorAlert($error)
    }

    private func delete(_ t: Tag) {
        Task {
            do {
                let _: Empty = try await chat.api.send("DELETE", "chat/tags/\(t.id)")
                chat.setTags(chat.tags.filter { $0.id != t.id })
            } catch {
                self.error = error.shownText
            }
        }
    }
}

/// A new tag, or one being changed.
struct TagEditor: View {
    let tag: Tag?
    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = tagColors[5]
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tên tag", text: $name)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
                Section("Màu") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: Space.m) {
                        ForEach(tagColors, id: \.self) { c in
                            Button { color = c } label: {
                                Circle()
                                    .fill(Color(hex: c))
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        if c == color { Image(systemName: "checkmark").font(.headline).foregroundStyle(.white) }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(c == color ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, Space.s)
                }
                Section {
                    HStack {
                        Text("Xem trước")
                        Spacer()
                        TagChip(tag: Tag(id: "", name: name.isEmpty ? String(localized: "Tag", bundle: .app) : name, color: color))
                    }
                }
            }
            .navigationTitle(tag == nil ? "Tag mới" : "Sửa tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .errorAlert($error)
            .onAppear {
                if let tag {
                    name = tag.name
                    color = tag.color
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        struct Answer: Decodable { var tags: [Tag] }
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let a: Answer = if let tag {
                    try await chat.api.send("PATCH", "chat/tags/\(tag.id)", json: ["name": clean, "color": color])
                } else {
                    try await chat.api.send("POST", "chat/tags", json: ["name": clean, "color": color])
                }
                chat.setTags(a.tags)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}

/// The tags of one conversation (ticks).
struct TagPickerSheet: View {
    let conversation: Conversation
    @Environment(ChatStore.self) private var chat
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []
    @State private var adding = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if chat.tags.isEmpty, !chat.tagsLoaded {
                    HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
                } else if chat.tags.isEmpty {
                    Text("Chưa có tag nào.").foregroundStyle(.secondary)
                }
                ForEach(chat.tags) { t in
                    Button {
                        if picked.contains(t.id) { picked.remove(t.id) } else { picked.insert(t.id) }
                    } label: {
                        HStack {
                            Circle().fill(Color(hex: t.color)).frame(width: Size.dot, height: Size.dot)
                            Text(t.name).foregroundStyle(.primary)
                            Spacer()
                            if picked.contains(t.id) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                }
                Button { adding = true } label: { Label("Tag mới", systemImage: "plus") }
            }
            .navigationTitle("Gắn tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm, action: save) }
            }
            .sheet(isPresented: $adding) { TagEditor(tag: nil) }
            .errorAlert($error)
            .onAppear { picked = Set(conversation.tagIds) }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        Task {
            do {
                try await chat.setTags(of: conversation, chat.tags.map(\.id).filter(picked.contains))
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
