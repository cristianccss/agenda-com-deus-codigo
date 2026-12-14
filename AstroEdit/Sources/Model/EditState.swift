import Foundation
import CoreGraphics

enum MaskKind: String, Codable, CaseIterable {
    case linear, radial, luminance, brush, sky, milkyWay, subject

    var title: String {
        switch self {
        case .linear: return "Gradiente linear"
        case .radial: return "Gradiente radial"
        case .luminance: return "Faixa de luminância"
        case .brush: return "Pincel"
        case .sky: return "Céu (auto)"
        case .milkyWay: return "Via Láctea (auto)"
        case .subject: return "Sujeito (IA)"
        }
    }

    var symbol: String {
        switch self {
        case .linear: return "square.bottomhalf.filled"
        case .radial: return "circle.dashed"
        case .luminance: return "circle.lefthalf.filled"
        case .brush: return "paintbrush.pointed"
        case .sky: return "cloud.moon"
        case .milkyWay: return "sparkles"
        case .subject: return "person.crop.circle"
        }
    }
}

struct BrushStroke: Codable, Hashable {
    var points: [CGPoint]      // normalizados 0…1, origem no topo-esquerdo
    var size: Double           // fração da largura
    var erase: Bool
}

struct MaskLayer: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var kind: MaskKind
    var enabled = true
    var invert = false
    /// Multiplica a máscara pela máscara da camada anterior (ex.: pincel ∩ faixa de luminância).
    var intersect = false
    var adjustments = Adjustments()

    // Linear / céu (branco em p0, preto em p1)
    var p0 = CGPoint(x: 0.5, y: 0.3)
    var p1 = CGPoint(x: 0.5, y: 0.6)

    // Radial / Via Láctea (raios normalizados pela largura)
    var center = CGPoint(x: 0.5, y: 0.5)
    var radiusX = 0.30
    var radiusY = 0.15
    var angle = 0.0            // radianos, sentido horário na tela
    var feather = 0.6          // 0.05…1

    // Faixa de luminância
    var lumLow = 0.45
    var lumHigh = 1.0
    var lumSmooth = 0.10

    // Pincel
    var strokes: [BrushStroke] = []
    var brushSize = 0.05
}

struct EditState: Codable, Hashable {
    var global = Adjustments()
    var masks: [MaskLayer] = []

    func scaled(_ k: Double) -> EditState {
        var s = self
        s.global = global.scaled(k)
        s.masks = masks.map { m in
            var m2 = m
            m2.adjustments = m.adjustments.scaled(k)
            return m2
        }
        return s
    }
}
