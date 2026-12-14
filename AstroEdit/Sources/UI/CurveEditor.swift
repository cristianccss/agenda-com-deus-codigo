import SwiftUI

/// Editor de curva: toque para criar um ponto, arraste para mover, arraste para fora para remover.
struct CurveEditor: View {
    @Binding var curve: ToneCurve
    var tint: Color
    let onBegin: () -> Void
    let onEnd: () -> Void

    @State private var dragIndex: Int?
    @State private var active = false
    @State private var readout: (Double, Double)?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                Canvas { ctx, sz in
                    // Grade
                    var grid = Path()
                    for i in 1..<4 {
                        let f = CGFloat(i) / 4
                        grid.move(to: CGPoint(x: f * sz.width, y: 0))
                        grid.addLine(to: CGPoint(x: f * sz.width, y: sz.height))
                        grid.move(to: CGPoint(x: 0, y: f * sz.height))
                        grid.addLine(to: CGPoint(x: sz.width, y: f * sz.height))
                    }
                    ctx.stroke(grid, with: .color(.white.opacity(0.12)), lineWidth: 0.5)
                    // Diagonal
                    var diag = Path()
                    diag.move(to: CGPoint(x: 0, y: sz.height))
                    diag.addLine(to: CGPoint(x: sz.width, y: 0))
                    ctx.stroke(diag, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    // Curva
                    let lut = curve.lut(size: 128)
                    var path = Path()
                    for (i, v) in lut.enumerated() {
                        let p = CGPoint(x: CGFloat(i) / 127 * sz.width, y: (1 - CGFloat(v)) * sz.height)
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    ctx.stroke(path, with: .color(tint), lineWidth: 2)
                    // Pontos
                    for (i, p) in curve.points.enumerated() {
                        let c = CGPoint(x: p.x * sz.width, y: (1 - p.y) * sz.height)
                        let r: CGFloat = i == dragIndex ? 7 : 5
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(.white))
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                                   with: .color(tint), lineWidth: 1.5)
                    }
                }
                if let r = readout {
                    Text("Entrada \(Int((r.0 * 255).rounded()))  →  Saída \(Int((r.1 * 255).rounded()))")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(6)
                }
            }
            .background(Color.black.opacity(0.35))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in handle(v.location, size: size) }
                    .onEnded { _ in
                        active = false; dragIndex = nil; readout = nil; onEnd()
                    }
            )
        }
    }

    private func handle(_ loc: CGPoint, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let x = min(max(loc.x / size.width, 0), 1)
        let yRaw = 1 - loc.y / size.height
        let y = min(max(yRaw, 0), 1)

        if !active {
            active = true
            onBegin()
            // Ponto existente próximo?
            var best: Int?
            var bestD = CGFloat.greatestFiniteMagnitude
            for (i, p) in curve.points.enumerated() {
                let d = hypot((p.x - x) * size.width, (p.y - y) * size.height)
                if d < bestD { bestD = d; best = i }
            }
            if let b = best, bestD < 28 {
                dragIndex = b
            } else {
                curve.points.append(CurvePoint(x: x, y: y))
                curve.points.sort { $0.x < $1.x }
                dragIndex = curve.points.firstIndex { abs($0.x - x) < 1e-9 && abs($0.y - y) < 1e-9 }
            }
        }
        guard let i = dragIndex, i < curve.points.count else { return }
        let last = curve.points.count - 1
        if i > 0 && i < last {
            // Arrastar bastante para fora remove o ponto
            if yRaw < -0.15 || yRaw > 1.15 {
                curve.points.remove(at: i)
                dragIndex = nil
                readout = nil
                return
            }
            let lo = curve.points[i - 1].x + 0.01
            let hi = curve.points[i + 1].x - 0.01
            curve.points[i].x = min(max(x, lo), hi)
        }
        curve.points[i].y = y
        readout = (curve.points[i].x, Double(y))
    }
}

struct CurvesPanel: View {
    @ObservedObject var model: EditorModel
    @Binding var adj: Adjustments
    @State private var channel = 0

    private var tint: Color {
        [Color.white, Color(red: 1, green: 0.45, blue: 0.45), Color(red: 0.45, green: 0.9, blue: 0.5),
         Color(red: 0.45, green: 0.65, blue: 1)][channel]
    }

    private var curveBinding: Binding<ToneCurve> {
        Binding(
            get: {
                switch channel {
                case 1: return adj.curves.r
                case 2: return adj.curves.g
                case 3: return adj.curves.b
                default: return adj.curves.rgb
                }
            },
            set: { v in
                switch channel {
                case 1: adj.curves.r = v
                case 2: adj.curves.g = v
                case 3: adj.curves.b = v
                default: adj.curves.rgb = v
                }
            })
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Picker("Canal", selection: $channel) {
                    Text("RGB").tag(0)
                    Text("R").tag(1)
                    Text("G").tag(2)
                    Text("B").tag(3)
                }
                .pickerStyle(.segmented)
                Button("Redefinir") {
                    model.pushUndo()
                    curveBinding.wrappedValue = ToneCurve()
                }
                .font(.system(size: 12))
                .tint(Theme.gold)
            }
            CurveEditor(curve: curveBinding, tint: tint,
                        onBegin: { model.beginEdit() }, onEnd: { model.endEdit() })
                .frame(height: 190)
            Text("Toque para criar pontos · arraste para fora para remover")
                .font(.system(size: 10)).foregroundStyle(.gray)
        }
    }
}
