import SwiftUI

/// The categories of spending, the person's own, used from one cycle to the next: a tap changes one, a swipe deletes
/// one (only when no spending is in it).
struct ExpenseCategoriesScreen: View {
    @Environment(ExpenseStore.self) private var store
    @State private var editing: ExpenseCategory?
    @State private var creating = false
    @State private var error: String?

    var body: some View {
        Group {
            if store.categories.isEmpty {
                if !store.categoriesLoaded {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState(
                        title: "Chưa có danh mục nào", symbol: "tag",
                        text: String(localized: "Danh mục giúp xem tiền chi vào đâu: ăn uống, đi lại, mua sắm…", bundle: .app),
                        action: EmptyAction(title: "Danh mục mới", symbol: "plus") { creating = true })
                }
            } else {
                List {
                    Section {
                        ForEach(store.categories) { c in
                            Button { editing = c } label: {
                                HStack(spacing: Space.m) {
                                    CategoryMark(category: c, size: 32)
                                    Text(c.name).foregroundStyle(.primary)
                                }
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Xoá", systemImage: "trash", role: .destructive) { delete(c) }
                            }
                        }
                    } footer: {
                        Text("Danh mục đang có khoản chi thì không xoá được; có thể đổi tên hoặc màu.")
                    }
                }
            }
        }
        .navigationTitle("Danh mục")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Danh mục mới", systemImage: "plus") { creating = true }
            }
        }
        .sheet(isPresented: $creating) { CategoryEditor(category: nil) { _ in } }
        .sheet(item: $editing) { c in CategoryEditor(category: c) { _ in } }
        .errorAlert($error)
        .refreshable { try? await store.loadCategories() }
        .task { try? await store.loadCategories() }
    }

    private func delete(_ c: ExpenseCategory) {
        Task {
            do { try await store.deleteCategory(c) } catch { self.error = error.shownText }
        }
    }
}

/// A new category (with names to start from: Ăn uống, Đi lại, Mua sắm…) or one changed: its name and its color.
struct CategoryEditor: View {
    let category: ExpenseCategory?
    /// The category saved (the expense form picks it).
    let onSaved: (ExpenseCategory) -> Void
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = tagColors[5]
    @State private var busy = false
    @State private var error: String?

    /// A name to start from, with a color of its own.
    private nonisolated struct Suggestion: Hashable, Sendable {
        var name: String
        var color: String
    }

    private static var suggestions: [Suggestion] {
        [
            Suggestion(name: String(localized: "Ăn uống", bundle: .app), color: "#F76B15"),
            Suggestion(name: String(localized: "Đi lại", bundle: .app), color: "#0090FF"),
            Suggestion(name: String(localized: "Mua sắm", bundle: .app), color: "#D6409F"),
            Suggestion(name: String(localized: "Hoá đơn", bundle: .app), color: "#3E63DD"),
            Suggestion(name: String(localized: "Nhà ở", bundle: .app), color: "#12A594"),
            Suggestion(name: String(localized: "Giải trí", bundle: .app), color: "#8E4EC6"),
            Suggestion(name: String(localized: "Sức khoẻ", bundle: .app), color: "#30A46C"),
            Suggestion(name: String(localized: "Học tập", bundle: .app), color: "#FFC53D"),
            Suggestion(name: String(localized: "Khác", bundle: .app), color: "#8B8D98"),
        ]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Tên danh mục", text: $name)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
                if category == nil, !unused.isEmpty {
                    Section("Gợi ý") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: Space.s)], spacing: Space.s) {
                            ForEach(unused, id: \.self) { s in
                                Button {
                                    name = s.name
                                    color = s.color
                                } label: {
                                    CategoryChip(
                                        category: ExpenseCategory(id: s.name, name: s.name, color: s.color),
                                        selected: name == s.name)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .cardInsets()
                    }
                }
                Section("Màu") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: Space.m) {
                        ForEach(tagColors, id: \.self) { c in
                            Button { color = c } label: {
                                Circle()
                                    .fill(Color(hex: c))
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        if c == color {
                                            Image(systemName: "checkmark").font(.headline).foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(c == color ? .isSelected : [])
                        }
                    }
                    .cardInsets()
                }
            }
            .navigationTitle(category == nil ? LocalizedStringKey("Danh mục mới") : LocalizedStringKey("Sửa danh mục"))
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm, action: save)
                        .disabled(busy || clean.isEmpty)
                }
            }
            .errorAlert($error)
            .onAppear {
                if let category {
                    name = category.name
                    color = category.color
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The suggestions not made yet.
    private var unused: [Suggestion] {
        let taken = Set(store.categories.map { $0.name.lowercased() })
        return Self.suggestions.filter { !taken.contains($0.name.lowercased()) }
    }

    private func save() {
        guard !clean.isEmpty, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let saved = try await store.saveCategory(category, name: clean, color: color)
                onSaved(saved)
                dismiss()
            } catch {
                self.error = error.shownText
            }
        }
    }
}
