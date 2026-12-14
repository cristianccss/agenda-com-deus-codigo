import SwiftUI

/// Alças sobre a foto para editar a forma da máscara selecionada (e pintar com o pincel).
struct MaskHandlesView: View {
    @ObservedObject var model: EditorModel
    let size: CGSize
    @State private var strokeActive = false

    private func norm(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x / max(size.width, 1), 0), 1), y: min(max(p.y / max(size.height, 1), 0), 1))
    }

    var body: some View {
        ZStack {
            if model.editingMasks, let id = model.selectedMaskID, let binding = model.maskBinding(id) {
                content(binding)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "maskArea")
    }

    @ViewBuilder
    private func content(_ mask: Binding<MaskLayer>) -> some View {
        let m = mask.wrappedValue
        if m.kind == .brush && model.brushMode {
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("maskArea"))
                        .onChanged { v in
                            let p = norm(v.location)
                            if !strokeActive { strokeActive = true; model.beginStroke(at: p) } else { model.extendStroke(to: p) }
                        }
                        .onEnded { _ in strokeActive = false; model.endEdit() }
                )
        } else if m.kind == .linear || m.kind == .sky {
            let a = CGPoint(x: m.p0.x * size.width, y: m.p0.y * size.height)
            let b = CGPoint(x: m.p1.x * size.width, y: m.p1.y * size.height)
            ZStack {
                Path { p in p.move(to: a); p.addLine(to: b) }
                    .stroke(Theme.gold, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                handle(at: a, fill: .white) { mask.wrappedValue.p0 = norm($0) }
                handle(at: b, fill: .black) { mask.wrappedValue.p1 = norm($0) }
            }
        } else if m.kind == .radial || m.kind == .milkyWay {
            let c = CGPoint(x: m.center.x * size.width, y: m.center.y * size.height)
            ZStack {
                Ellipse()
                    .stroke(Theme.gold, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .frame(width: max(8, 2 * m.radiusX * size.width), height: max(8, 2 * m.radiusY * size.width))
                    .rotationEffect(.radians(m.angle))
                    .position(c)
                    .allowsHitTesting(false)
                handle(at: c, fill: .white) { mask.wrappedValue.center = norm($0) }
            }
        }
    }

    private func handle(at p: CGPoint, fill: Color, onMove: @escaping (CGPoint) -> Void) -> some View {
        Circle()
            .fill(fill)
            .overlay(Circle().stroke(Theme.gold, lineWidth: 2.5))
            .frame(width: 26, height: 26)
            .contentShape(Circle().inset(by: -14))
            .position(p)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("maskArea"))
                    .onChanged { v in
                        model.beginEdit()
                        onMove(v.location)
                    }
                    .onEnded { _ in model.endEdit() }
            )
    }
}
