import Foundation
import CoreGraphics

// MARK: - Curvas

struct CurvePoint: Codable, Hashable {
    var x: Double
    var y: Double
}

/// Curva tonal (pontos 0...1) com interpolação cúbica monotônica (Fritsch–Carlson).
struct ToneCurve: Codable, Hashable {
    var points: [CurvePoint]

    init(points: [CurvePoint] = [CurvePoint(x: 0, y: 0), CurvePoint(x: 1, y: 1)]) {
        self.points = points
    }

    static func through(_ pts: [(Double, Double)]) -> ToneCurve {
        ToneCurve(points: pts.map { CurvePoint(x: $0.0, y: $0.1) })
    }

    var isIdentity: Bool { points.allSatisfy { abs($0.x - $0.y) < 0.0005 } }

    func scaled(_ k: Double) -> ToneCurve {
        ToneCurve(points: points.map { CurvePoint(x: $0.x, y: $0.x + ($0.y - $0.x) * k) })
    }

    /// Avalia a curva em `size` amostras uniformes entre 0 e 1.
    func lut(size: Int = 256) -> [Float] {
        let pts = points.sorted { $0.x < $1.x }
        let n = pts.count
        guard n >= 2, size >= 2 else {
            return (0..<max(size, 2)).map { Float($0) / Float(max(size, 2) - 1) }
        }
        var dx = [Double](), slope = [Double]()
        for i in 0..<(n - 1) {
            let d = max(pts[i + 1].x - pts[i].x, 1e-6)
            dx.append(d)
            slope.append((pts[i + 1].y - pts[i].y) / d)
        }
        var m = [Double](repeating: 0, count: n)
        m[0] = slope[0]
        m[n - 1] = slope[n - 2]
        if n > 2 {
            for i in 1..<(n - 1) {
                m[i] = slope[i - 1] * slope[i] <= 0 ? 0 : (slope[i - 1] + slope[i]) / 2
            }
        }
        for i in 0..<(n - 1) {
            if slope[i] == 0 {
                m[i] = 0; m[i + 1] = 0
            } else {
                let a = m[i] / slope[i], b = m[i + 1] / slope[i]
                let s = a * a + b * b
                if s > 9 {
                    let t = 3 / s.squareRoot()
                    m[i] = t * a * slope[i]
                    m[i + 1] = t * b * slope[i]
                }
            }
        }
        var out = [Float](repeating: 0, count: size)
        var seg = 0
        for k in 0..<size {
            let x = Double(k) / Double(size - 1)
            if x <= pts[0].x { out[k] = Float(min(max(pts[0].y, 0), 1)); continue }
            if x >= pts[n - 1].x { out[k] = Float(min(max(pts[n - 1].y, 0), 1)); continue }
            while seg < n - 2 && x > pts[seg + 1].x { seg += 1 }
            let t = (x - pts[seg].x) / dx[seg]
            let t2 = t * t, t3 = t2 * t
            let h00 = 2 * t3 - 3 * t2 + 1
            let h10 = t3 - 2 * t2 + t
            let h01 = -2 * t3 + 3 * t2
            let h11 = t3 - t2
            let y = h00 * pts[seg].y + h10 * dx[seg] * m[seg] + h01 * pts[seg + 1].y + h11 * dx[seg] * m[seg + 1]
            out[k] = Float(min(max(y, 0), 1))
        }
        return out
    }
}

struct ColorCurves: Codable, Hashable {
    var rgb = ToneCurve()
    var r = ToneCurve()
    var g = ToneCurve()
    var b = ToneCurve()

    var isIdentity: Bool { rgb.isIdentity && r.isIdentity && g.isIdentity && b.isIdentity }

    func scaled(_ k: Double) -> ColorCurves {
        ColorCurves(rgb: rgb.scaled(k), r: r.scaled(k), g: g.scaled(k), b: b.scaled(k))
    }
}

// MARK: - HSL

enum HSLBand: Int, CaseIterable, Codable, Identifiable {
    case red, orange, yellow, green, aqua, blue, purple, magenta

    var id: Int { rawValue }

    var centerHue: Double { [0, 30, 60, 120, 180, 225, 270, 315][rawValue] }

    var title: String {
        ["Vermelho", "Laranja", "Amarelo", "Verde", "Aqua", "Azul", "Roxo", "Magenta"][rawValue]
    }
}

struct HSLShift: Codable, Hashable {
    var hue = 0.0
    var sat = 0.0
    var lum = 0.0

    var isZero: Bool { abs(hue) < 0.01 && abs(sat) < 0.01 && abs(lum) < 0.01 }
}

// MARK: - Ajustes

/// Conjunto de ajustes — usado tanto no global quanto em cada máscara.
/// Escalas: exposição em EV (−4…4); demais em −100…100 (clareza 0…100).
struct Adjustments: Codable, Hashable {
    var exposure = 0.0
    var contrast = 0.0
    var highlights = 0.0
    var shadows = 0.0
    var whites = 0.0
    var blacks = 0.0
    var temperature = 0.0
    var tint = 0.0
    var vibrance = 0.0
    var saturation = 0.0
    var clarity = 0.0
    var dehaze = 0.0
    var curves = ColorCurves()
    var hsl: [HSLShift] = Array(repeating: HSLShift(), count: 8)

    /// Precisa do cubo 3D (tudo exceto exposição e clareza).
    var needsCube: Bool {
        abs(contrast) > 0.01 || abs(highlights) > 0.01 || abs(shadows) > 0.01
            || abs(whites) > 0.01 || abs(blacks) > 0.01 || abs(temperature) > 0.01
            || abs(tint) > 0.01 || abs(vibrance) > 0.01 || abs(saturation) > 0.01
            || abs(dehaze) > 0.01 || !curves.isIdentity || hsl.contains { !$0.isZero }
    }

    var isIdentity: Bool { !needsCube && abs(exposure) < 0.001 && clarity < 0.5 }

    /// Chave de cache do cubo (exposição e clareza não entram no cubo).
    var cubeKey: Adjustments {
        var k = self
        k.exposure = 0
        k.clarity = 0
        return k
    }

    func scaled(_ k: Double) -> Adjustments {
        var a = self
        a.exposure *= k; a.contrast *= k; a.highlights *= k; a.shadows *= k
        a.whites *= k; a.blacks *= k; a.temperature *= k; a.tint *= k
        a.vibrance *= k; a.saturation *= k; a.clarity *= k; a.dehaze *= k
        a.curves = curves.scaled(k)
        a.hsl = hsl.map { HSLShift(hue: $0.hue * k, sat: $0.sat * k, lum: $0.lum * k) }
        return a
    }
}
