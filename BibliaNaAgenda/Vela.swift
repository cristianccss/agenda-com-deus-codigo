import SwiftUI

/// Forma de gota da chama (base redonda, ponta fina).
struct Gota: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + h * 0.72),
                   control1: CGPoint(x: r.midX + w * 0.18, y: r.minY + h * 0.28),
                   control2: CGPoint(x: r.maxX, y: r.minY + h * 0.45))
        p.addArc(center: CGPoint(x: r.midX, y: r.minY + h * 0.72), radius: w / 2,
                 startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   control1: CGPoint(x: r.minX, y: r.minY + h * 0.45),
                   control2: CGPoint(x: r.midX - w * 0.18, y: r.minY + h * 0.28))
        return p
    }
}

/// Chama com várias camadas (brilho, chama laranja, miolo claro, base azul) que tremula sozinha.
struct Chama: View {
    var altura: CGFloat = 30
    @Environment(\.accessibilityReduceMotion) private var reduzir
    var body: some View {
        // 30 quadros por segundo bastam para a chama (poupa bateria em iPhone antigo e com várias velas).
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduzir)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let estica = 1 + 0.07 * sin(t * 9.3) + 0.04 * sin(t * 23.7)
            let inclina = 3.5 * sin(t * 4.1) + 2 * sin(t * 13.3)
            let pisca = 0.85 + 0.15 * sin(t * 17.9)
            ZStack(alignment: .bottom) {
                Circle()
                    .fill(RadialGradient(colors: [Color.orange.opacity(0.55 * pisca), .clear],
                                         center: .center, startRadius: 0, endRadius: altura * 0.9))
                    .frame(width: altura * 1.8, height: altura * 1.8)
                    .offset(y: altura * 0.45)
                    .blendMode(.plusLighter)
                Gota()
                    .fill(LinearGradient(stops: [
                        .init(color: Color(red: 1, green: 0.42, blue: 0.08).opacity(0.0), location: 0),
                        .init(color: Color(red: 1, green: 0.50, blue: 0.10), location: 0.25),
                        .init(color: Color(red: 1, green: 0.78, blue: 0.25), location: 0.65),
                        .init(color: Color(red: 1, green: 0.90, blue: 0.55), location: 1),
                    ], startPoint: .top, endPoint: .bottom))
                    .frame(width: altura * 0.48, height: altura)
                    .blur(radius: 0.6)
                Gota()
                    .fill(LinearGradient(colors: [Color(red: 1, green: 0.96, blue: 0.80), .white],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: altura * 0.22, height: altura * 0.5)
                    .offset(y: -altura * 0.08)
                    .blur(radius: 0.8)
                Ellipse()
                    .fill(Color(red: 0.35, green: 0.55, blue: 1).opacity(0.65))
                    .frame(width: altura * 0.2, height: altura * 0.14)
                    .offset(y: -altura * 0.02)
                    .blur(radius: 1)
            }
            .scaleEffect(x: 1, y: estica, anchor: .bottom)
            .rotationEffect(.degrees(inclina), anchor: .bottom)
        }
        .frame(width: altura * 0.6, height: altura)
        .allowsHitTesting(false)
    }
}

/// Velinha pequena que fica ao lado de cada compromisso. Toque para acender.
struct VelaPequena: View {
    let acesa: Bool
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                if acesa { Chama(altura: 26).transition(.scale(scale: 0.1, anchor: .bottom).combined(with: .opacity)) }
            }
            .frame(height: 26)
            Rectangle().fill(Color(white: 0.2)).frame(width: 1.5, height: 4)   // pavio
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.98, blue: 0.93), Color(red: 0.90, green: 0.85, blue: 0.74)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay(alignment: .top) {
                    Capsule().fill(Color.white.opacity(0.7)).frame(width: 10, height: 3).offset(y: 1)
                }
                .frame(width: 16, height: 26)
                .shadow(color: acesa ? .orange.opacity(0.35) : .clear, radius: 6)
        }
        .frame(width: 40, height: 60)
        .contentShape(Rectangle())
        .accessibilityLabel(acesa ? "Vela acesa" : "Acender vela")
    }
}
