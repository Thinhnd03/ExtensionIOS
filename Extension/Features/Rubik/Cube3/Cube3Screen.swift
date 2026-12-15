import SwiftUI

/// Rubik → 3×3: the ways to solve it (CFOP first, as on the web), each with its level and its steps in a line; a
/// method opens its steps (`MethodScreen`).
struct Cube3Screen: View {
    private let catalog = Cube3Catalog.shared

    var body: some View {
        List {
            Section {
                ForEach(catalog.methods) { method in
                    NavigationLink {
                        MethodScreen(method: method)
                    } label: {
                        MethodRow(title: method.title.text, level: method.level.text, text: method.summary.text)
                    }
                }
            } footer: {
                Text("Chọn cách giải để tập.")
            }
        }
        .navigationTitle("Rubik 3×3")
    }
}

/// Rubik → 3×3 → a method: its steps in solving order, each opening its cases (`CaseTrainerScreen`).
struct MethodScreen: View {
    let method: Cube3Catalog.Method

    var body: some View {
        List {
            Section {
                ForEach(Array(method.steps.enumerated()), id: \.element.id) { index, step in
                    NavigationLink {
                        CaseTrainerScreen(file: step.file, method: method.title.text)
                    } label: {
                        MethodRow(title: step.title.text, level: nil, text: step.text.text, number: index + 1)
                    }
                }
            } footer: {
                Text(verbatim: method.lead.text)
            }
        }
        .navigationTitle(Text(verbatim: method.title.text))
    }
}

/// A method or a step in a list: its tile (the cube, or the step's number), its name, its level, a line under it.
private struct MethodRow: View {
    let title: String
    let level: String?
    let text: String
    var number: Int? = nil

    var body: some View {
        HStack(spacing: Space.m) {
            Group {
                if let number {
                    Text(verbatim: "\(number)").font(.system(size: 17, weight: .bold, design: .rounded))
                } else {
                    Image(systemName: "square.grid.3x3.fill").font(.system(size: 17, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Color.purple.gradient, in: .rect(cornerRadius: Radius.tile(34), style: .continuous))
            VStack(alignment: .leading, spacing: Space.xxs) {
                HStack(spacing: Space.s) {
                    Text(verbatim: title).font(.body.weight(.semibold))
                    if let level {
                        Text(verbatim: level)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, Space.s)
                            .padding(.vertical, Space.xxs)
                            .background(.tint.opacity(0.15), in: .capsule)
                            .foregroundStyle(.tint)
                    }
                }
                Text(verbatim: text).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Space.xs)
    }
}
