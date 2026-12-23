import SwiftUI

/// A category's color as a round mark (with its first letter), as in the history and the pickers.
struct CategoryMark: View {
    let category: ExpenseCategory?
    var size: CGFloat = Size.swatch

    var body: some View {
        let hex = category?.color ?? "#8B8D98"
        Circle()
            .fill(Color(hex: hex).gradient)
            .frame(width: size, height: size)
            .overlay {
                Text(verbatim: String(category?.name.prefix(1) ?? "?").uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.readable(onHex: hex))
            }
            .accessibilityHidden(true)
    }
}

/// A category to pick: a capsule of its color, filled when chosen.
struct CategoryChip: View {
    let category: ExpenseCategory
    let selected: Bool

    var body: some View {
        let color = Color(hex: category.color)
        Text(category.name)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity)
            .foregroundStyle(selected ? Color.readable(onHex: category.color) : color)
            .background(selected ? AnyShapeStyle(color) : AnyShapeStyle(color.opacity(0.15)), in: .capsule)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The categories to pick one from, in a list's card; with none yet, where to make the first.
struct CategoryPicker: View {
    @Binding var selection: String?
    @Environment(ExpenseStore.self) private var store

    var body: some View {
        if store.categories.isEmpty {
            Text("Chưa có danh mục nào. Mở tab Mở rộng, bấm nút ••• ở góc trên bên phải để tạo.")
                .foregroundStyle(.secondary)
        } else {
            BalancedRows(items: store.categories) { c in
                Button { selection = c.id } label: {
                    CategoryChip(category: c, selected: c.id == selection)
                }
                .buttonStyle(.plain)
            }
            .cardInsets()
        }
    }
}
