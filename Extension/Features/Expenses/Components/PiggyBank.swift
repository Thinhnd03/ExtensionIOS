import SwiftUI

/// A piggy bank filled from the bottom with the part of the money left (0...1): green, then orange, then red.
struct PiggyBank: View {
    let fraction: Double

    var body: some View {
        ZStack {
            PiggyShape()
                .fill(Color(.tertiarySystemFill))
            PiggyShape()
                .fill(color.gradient)
                .mask {
                    GeometryReader { g in
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            Rectangle().frame(height: g.size.height * fraction)
                        }
                    }
                }
            PiggyShape()
                .stroke(color, lineWidth: 2)
            PiggyDetails() // dark on any fill, so the eye and the slot always show
                .stroke(.black.opacity(0.45), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        }
        .aspectRatio(100 / 80, contentMode: .fit)
        .animation(.smooth, value: fraction)
        .accessibilityHidden(true)
    }

    private var color: Color {
        fraction > 0.5 ? .green : fraction > 0.2 ? .orange : .red
    }
}

/// The pig's outline, facing right, drawn on a 100 x 80 grid: body, snout, ear, legs, tail.
private nonisolated struct PiggyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 100
        let sy = rect.height / 80
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy)
        }
        func rounded(_ frame: CGRect, _ radius: CGFloat) -> Path {
            Path(roundedRect: frame, cornerSize: CGSize(width: radius * sx, height: radius * sy))
        }
        var ear = Path()
        ear.move(to: CGPoint(x: rect.minX + 56 * sx, y: rect.minY + 22 * sy))
        ear.addLine(to: CGPoint(x: rect.minX + 64 * sx, y: rect.minY + 4 * sy))
        ear.addLine(to: CGPoint(x: rect.minX + 74 * sx, y: rect.minY + 24 * sy))
        ear.closeSubpath()
        // one outline (the parts joined, so the stroke goes only around the pig)
        return Path(ellipseIn: r(8, 16, 80, 54)) // body
            .union(rounded(r(82, 34, 15, 18), 6)) // snout
            .union(rounded(r(22, 58, 13, 20), 4)) // legs
            .union(rounded(r(60, 58, 13, 20), 4))
            .union(ear)
            .union(Path(ellipseIn: r(1, 34, 10, 10))) // tail
    }
}

/// The coin slot on its back and its eye.
private nonisolated struct PiggyDetails: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 100
        let sy = rect.height / 80
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 38 * sx, y: rect.minY + 24 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 54 * sx, y: rect.minY + 24 * sy))
        p.addEllipse(in: CGRect(x: rect.minX + 70 * sx, y: rect.minY + 32 * sy, width: 3 * sx, height: 3 * sy))
        return p
    }
}
