import Foundation
import CoreGraphics

enum PresetCategory: String, CaseIterable, Identifiable {
    case milkyWay = "Via Láctea"
    case golden = "Golden hour"
    case sunset = "Sol"
    case moon = "Lua"

    var id: String { rawValue }
}

struct Preset: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let category: PresetCategory
    let symbol: String
    let build: (PhotoAnalysis) -> EditState
}

// MARK: - Fábricas de máscara

private func adj(_ f: (inout Adjustments) -> Void) -> Adjustments {
    var a = Adjustments()
    f(&a)
    return a
}

private func clampY(_ y: Double) -> Double { min(max(y, 0.02), 0.98) }

extension MaskLayer {
    /// Céu: branco no alto, preto logo abaixo do horizonte detectado.
    static func sky(_ a: PhotoAnalysis, _ adjustments: Adjustments) -> MaskLayer { sky(a, "Céu", adjustments) }

    static func sky(_ a: PhotoAnalysis, _ name: String, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: name, kind: .sky)
        m.p0 = CGPoint(x: 0.5, y: clampY(a.horizon - 0.06))
        m.p1 = CGPoint(x: 0.5, y: clampY(a.horizon + 0.01))
        m.adjustments = adjustments
        return m
    }

    /// Solo: o inverso do céu.
    static func ground(_ a: PhotoAnalysis, _ adjustments: Adjustments) -> MaskLayer { ground(a, "Solo", adjustments) }

    static func ground(_ a: PhotoAnalysis, _ name: String, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: name, kind: .linear)
        m.p0 = CGPoint(x: 0.5, y: clampY(a.horizon - 0.06))
        m.p1 = CGPoint(x: 0.5, y: clampY(a.horizon + 0.01))
        m.invert = true
        m.adjustments = adjustments
        return m
    }

    /// Faixa de céu superior (escurece o alto do quadro).
    static func topGradient(_ a: PhotoAnalysis, _ adjustments: Adjustments) -> MaskLayer { topGradient(a, "Céu superior", adjustments) }

    static func topGradient(_ a: PhotoAnalysis, _ name: String, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: name, kind: .linear)
        m.p0 = CGPoint(x: 0.5, y: 0.0)
        m.p1 = CGPoint(x: 0.5, y: clampY(a.horizon * 0.85))
        m.adjustments = adjustments
        return m
    }

    /// Faixa do solo (clareia o primeiro plano).
    static func bottomGradient(_ a: PhotoAnalysis, _ adjustments: Adjustments) -> MaskLayer { bottomGradient(a, "Primeiro plano", adjustments) }

    static func bottomGradient(_ a: PhotoAnalysis, _ name: String, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: name, kind: .linear)
        m.p0 = CGPoint(x: 0.5, y: 1.0)
        m.p1 = CGPoint(x: 0.5, y: clampY(a.horizon + 0.02))
        m.adjustments = adjustments
        return m
    }

    static func radial(name: String, center: CGPoint, rx: Double, ry: Double, angle: Double = 0,
                       feather: Double = 0.7, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: name, kind: .radial)
        m.center = center
        m.radiusX = rx
        m.radiusY = ry
        m.angle = angle
        m.feather = feather
        m.adjustments = adjustments
        return m
    }

    static func milkyWay(_ a: PhotoAnalysis, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: "Via Láctea", kind: .milkyWay)
        if let g = a.milkyWay {
            m.center = g.center; m.radiusX = g.radiusX; m.radiusY = g.radiusY; m.angle = g.angle
        } else {
            m.center = CGPoint(x: 0.5, y: max(0.15, a.horizon * 0.5))
            m.radiusX = 0.5; m.radiusY = 0.14; m.angle = -0.6
        }
        m.feather = 0.75
        m.adjustments = adjustments
        return m
    }

    static func luminance(name: String, low: Double, high: Double, smooth: Double = 0.1,
                          intersect: Bool, _ adjustments: Adjustments) -> MaskLayer {
        var m = MaskLayer(name: name, kind: .luminance)
        m.lumLow = low; m.lumHigh = high; m.lumSmooth = smooth
        m.intersect = intersect
        m.adjustments = adjustments
        return m
    }
}

// MARK: - Presets

enum Presets {
    static let all: [Preset] = [cosmos10, cosmosSoft, ouro10, solFogo, albaRosa, luaNascente]

    // ---- Via Láctea -------------------------------------------------------------------

    static func cosmosState(_ a: PhotoAnalysis) -> EditState {
        var s = EditState()
        s.global = adj {
            $0.temperature = -12; $0.tint = -2; $0.vibrance = 7; $0.contrast = 8
            // Curva tonal: aprofunda sombras, levanta tons claros
            $0.curves.rgb = .through([(0, 0), (0.22, 0.18), (0.5, 0.5), (0.78, 0.83), (1, 1)])
            // Canal R: equilibra o calor nas nuvens de estrelas
            $0.curves.r = .through([(0, 0), (0.75, 0.77), (1, 1)])
            // Canal G: reduz o verde do céu
            $0.curves.g = .through([(0, 0), (0.5, 0.487), (1, 1)])
            // Canal B: refina o frio mantendo a Via Láctea quente
            $0.curves.b = .through([(0, 0.012), (0.3, 0.315), (0.8, 0.78), (1, 1)])
            $0.hsl[HSLBand.orange.rawValue] = HSLShift(hue: 4, sat: 16, lum: 6)
            $0.hsl[HSLBand.yellow.rawValue] = HSLShift(hue: 0, sat: 8, lum: 4)
            $0.hsl[HSLBand.blue.rawValue] = HSLShift(hue: 0, sat: 8, lum: -14)
            $0.hsl[HSLBand.aqua.rawValue] = HSLShift(hue: 0, sat: -10, lum: -6)
        }
        s.masks = [
            .sky(a, "Céu escuro", adj { $0.exposure = -0.35; $0.contrast = 12; $0.dehaze = 8 }),
            .milkyWay(a, adj { $0.exposure = 0.25; $0.contrast = 22; $0.temperature = 16; $0.clarity = 25; $0.vibrance = 10 }),
            .luminance(name: "Nuvens de estrelas", low: 0.45, high: 1.0, smooth: 0.12, intersect: true,
                       adj { $0.exposure = 0.5; $0.whites = 25; $0.clarity = 20 }),
            .ground(a, "Solo", adj { $0.temperature = -6; $0.saturation = -10 }),
            .luminance(name: "Luzes douradas", low: 0.70, high: 1.0, smooth: 0.08, intersect: true,
                       adj { $0.highlights = -35; $0.temperature = 22; $0.tint = 15 }),
            MaskLayer(name: "Sujeito", kind: .subject, adjustments: adj { $0.saturation = -22; $0.highlights = -20 })
        ]
        return s
    }

    static let cosmos10 = Preset(id: "cosmos10", name: "Cosmos 10", subtitle: "Via Láctea dramática",
                                 category: .milkyWay, symbol: "sparkles", build: cosmosState)

    static let cosmosSoft = Preset(id: "cosmos-suave", name: "Cosmos Natural", subtitle: "Mesma receita, 55%",
                                   category: .milkyWay, symbol: "moon.stars") { cosmosState($0).scaled(0.55) }

    // ---- Golden hour ------------------------------------------------------------------

    static let ouro10 = Preset(id: "ouro10", name: "Ouro 10", subtitle: "Golden hour cinematográfico",
                               category: .golden, symbol: "sun.haze") { a in
        var s = EditState()
        s.global = adj {
            $0.contrast = 10; $0.highlights = -25; $0.shadows = 18; $0.whites = 8; $0.blacks = -6
            $0.vibrance = 14; $0.temperature = 8; $0.clarity = 12
            // Canal R: aquece a borda iluminada (191 → 203)
            $0.curves.r = .through([(0, 0), (0.5, 0.5), (0.749, 0.797), (1, 1)])
            $0.hsl[HSLBand.orange.rawValue] = HSLShift(hue: 8, sat: 22, lum: 4)
            $0.hsl[HSLBand.yellow.rawValue] = HSLShift(hue: 0, sat: 10, lum: 0)
            $0.hsl[HSLBand.blue.rawValue] = HSLShift(hue: 8, sat: -8, lum: -9)
        }
        s.masks = [
            .radial(name: "Luz nas nuvens", center: a.brightCenter, rx: 0.38, ry: 0.16, feather: 0.7,
                    adj { $0.highlights = -30; $0.contrast = 14; $0.clarity = 22; $0.temperature = 14; $0.saturation = 10 }),
            .luminance(name: "Cristas iluminadas", low: 0.62, high: 1.0, smooth: 0.1, intersect: false,
                       adj { $0.exposure = 0.25; $0.whites = 20; $0.temperature = 10 }),
            .topGradient(a, adj { $0.exposure = -0.25; $0.contrast = 12; $0.saturation = 8; $0.temperature = -4 }),
            .bottomGradient(a, adj { $0.exposure = 0.2; $0.shadows = 25; $0.contrast = 6 })
        ]
        return s
    }

    // ---- Sol (pôr / nascer) -----------------------------------------------------------

    static let solFogo = Preset(id: "sol-fogo", name: "Pôr do Sol Fogo", subtitle: "Laranjas intensos, azul profundo",
                                category: .sunset, symbol: "sunset") { a in
        var s = EditState()
        s.global = adj {
            $0.contrast = 18; $0.highlights = -35; $0.shadows = 15; $0.blacks = -10
            $0.vibrance = 22; $0.saturation = 6; $0.temperature = 20; $0.tint = 6; $0.clarity = 14
            $0.curves.rgb = .through([(0, 0), (0.25, 0.22), (0.75, 0.79), (1, 1)])
            $0.curves.r = .through([(0, 0), (0.5, 0.53), (0.75, 0.80), (1, 1)])
            $0.hsl[HSLBand.red.rawValue] = HSLShift(hue: 0, sat: 15, lum: -5)
            $0.hsl[HSLBand.orange.rawValue] = HSLShift(hue: 4, sat: 35, lum: 8)
            $0.hsl[HSLBand.yellow.rawValue] = HSLShift(hue: 0, sat: 15, lum: 0)
            $0.hsl[HSLBand.blue.rawValue] = HSLShift(hue: 0, sat: -5, lum: -18)
            $0.hsl[HSLBand.purple.rawValue] = HSLShift(hue: 0, sat: 12, lum: 0)
        }
        s.masks = [
            .radial(name: "Sol", center: a.brightCenter, rx: 0.30, ry: 0.20, feather: 0.8,
                    adj { $0.highlights = -45; $0.temperature = 12; $0.saturation = 15 }),
            .topGradient(a, adj { $0.exposure = -0.4; $0.contrast = 15 }),
            .bottomGradient(a, adj { $0.exposure = 0.15; $0.shadows = 20; $0.temperature = 6 })
        ]
        return s
    }

    static let albaRosa = Preset(id: "alba-rosa", name: "Nascer Rosa", subtitle: "Rosa e turquesa suaves",
                                 category: .sunset, symbol: "sunrise") { a in
        var s = EditState()
        s.global = adj {
            $0.contrast = 8; $0.highlights = -20; $0.shadows = 20; $0.vibrance = 20
            $0.temperature = -4; $0.tint = 10
            $0.curves.b = .through([(0, 0), (0.2, 0.23), (1, 1)])
            $0.curves.r = .through([(0, 0), (0.75, 0.78), (1, 1)])
            $0.hsl[HSLBand.magenta.rawValue] = HSLShift(hue: 0, sat: 20, lum: 0)
            $0.hsl[HSLBand.red.rawValue] = HSLShift(hue: 0, sat: 10, lum: 0)
            $0.hsl[HSLBand.orange.rawValue] = HSLShift(hue: 0, sat: 12, lum: 5)
            $0.hsl[HSLBand.aqua.rawValue] = HSLShift(hue: 0, sat: 12, lum: -6)
            $0.hsl[HSLBand.blue.rawValue] = HSLShift(hue: 0, sat: 6, lum: -10)
        }
        s.masks = [
            .radial(name: "Brilho do amanhecer", center: a.brightCenter, rx: 0.32, ry: 0.18, feather: 0.8,
                    adj { $0.temperature = 14; $0.tint = 6; $0.highlights = -25; $0.clarity = 15; $0.saturation = 8 }),
            .topGradient(a, adj { $0.exposure = -0.2 }),
            .bottomGradient(a, adj { $0.shadows = 20 })
        ]
        return s
    }

    // ---- Lua --------------------------------------------------------------------------

    static let luaNascente = Preset(id: "lua", name: "Lua Nascente", subtitle: "Detalhe na lua, horizonte âmbar",
                                    category: .moon, symbol: "moonphase.waxing.gibbous") { a in
        var s = EditState()
        s.global = adj {
            $0.contrast = 10; $0.shadows = 12; $0.blacks = -8; $0.vibrance = 10; $0.temperature = -4
            $0.hsl[HSLBand.orange.rawValue] = HSLShift(hue: 0, sat: 15, lum: 4)
            $0.hsl[HSLBand.blue.rawValue] = HSLShift(hue: 0, sat: 6, lum: -12)
        }
        var horizonBand = MaskLayer(name: "Horizonte âmbar", kind: .linear)
        horizonBand.p0 = CGPoint(x: 0.5, y: clampY(a.horizon + 0.02))
        horizonBand.p1 = CGPoint(x: 0.5, y: clampY(a.horizon - 0.14))
        horizonBand.adjustments = adj { $0.temperature = 18; $0.saturation = 12; $0.exposure = 0.15 }
        s.masks = [
            .topGradient(a, "Céu", adj { $0.exposure = -0.35; $0.dehaze = 10; $0.contrast = 10 }),
            horizonBand,
            .radial(name: "Halo", center: a.brightCenter, rx: 0.22, ry: 0.22, feather: 0.9,
                    adj { $0.exposure = -0.15; $0.highlights = -20 }),
            .radial(name: "Lua", center: a.brightCenter, rx: 0.07, ry: 0.07, feather: 0.5,
                    adj { $0.highlights = -65; $0.whites = -20; $0.contrast = 25; $0.clarity = 35; $0.temperature = 6 }),
            .bottomGradient(a, "Solo", adj { $0.shadows = 15 })
        ]
        return s
    }
}
