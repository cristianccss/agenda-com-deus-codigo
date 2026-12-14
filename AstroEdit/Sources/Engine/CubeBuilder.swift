import Foundation

/// Constrói LUTs 3D (CIColorCube) com todo o "look": balanço de branco, tons, saturação,
/// mixer HSL e curvas. Os valores de entrada/saída do cubo ficam em sRGB codificado
/// (perceptual) — é como Lightroom/Photoshop se comportam.
enum CubeBuilder {
    static let dimension = 64

    // MARK: Helpers numéricos

    @inline(__always) static func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }

    @inline(__always) static func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
        if b <= a { return x >= b ? 1 : 0 }
        let t = clamp01((x - a) / (b - a))
        return t * t * (3 - 2 * t)
    }

    @inline(__always) static func lookup(_ lut: [Float], _ x: Float) -> Float {
        let last = lut.count - 1
        let f = clamp01(x) * Float(last)
        let i = Int(f)
        let j = min(i + 1, last)
        let t = f - Float(i)
        return lut[i] * (1 - t) + lut[j] * t
    }

    static func srgbEncode(_ x: Float) -> Float {
        let v = clamp01(x)
        return v <= 0.0031308 ? 12.92 * v : 1.055 * powf(v, 1 / 2.4) - 0.055
    }

    // MARK: Tom (por canal)

    struct Tone {
        var contrast: Float, shadows: Float, highlights: Float
        var whites: Float, blacks: Float, dehaze: Float
    }

    static func toneValue(_ x: Float, _ t: Tone) -> Float {
        var v = x
        if t.dehaze != 0 {
            if t.dehaze > 0 {
                let bp = 0.09 * t.dehaze
                v = (v - bp) / (1 - bp)
            } else {
                let k = -t.dehaze * 0.28
                v += k * (0.55 - v)
            }
        }
        if t.contrast != 0 {
            let s1 = v * v * (3 - 2 * v)
            let s2 = s1 * s1 * (3 - 2 * s1)
            let amount = t.contrast > 0 ? t.contrast : t.contrast * 0.7
            v += amount * (s2 - v)
        }
        if t.shadows != 0 { v += t.shadows * 0.26 * (1 - smoothstep(0, 0.6, v)) }
        if t.highlights != 0 { v += t.highlights * 0.26 * smoothstep(0.4, 1, v) }
        if t.whites != 0 { v += t.whites * 0.15 * smoothstep(0.6, 1, v) }
        if t.blacks != 0 { v += t.blacks * 0.12 * (1 - smoothstep(0, 0.35, v)) }
        return clamp01(v)
    }

    // MARK: HSL

    @inline(__always) static func rgbToHSL(_ r: Float, _ g: Float, _ b: Float) -> (h: Float, s: Float, l: Float) {
        let mx = max(r, max(g, b)), mn = min(r, min(g, b))
        let l = (mx + mn) / 2
        let d = mx - mn
        if d < 1e-6 { return (0, 0, l) }
        let s = l > 0.5 ? d / max(2 - mx - mn, 1e-6) : d / max(mx + mn, 1e-6)
        var h: Float
        if mx == r { h = (g - b) / d + (g < b ? 6 : 0) }
        else if mx == g { h = (b - r) / d + 2 }
        else { h = (r - g) / d + 4 }
        h *= 60
        return (h, s, l)
    }

    @inline(__always) static func hue2rgb(_ p: Float, _ q: Float, _ t0: Float) -> Float {
        var t = t0
        if t < 0 { t += 1 }
        if t > 1 { t -= 1 }
        if t < 1.0 / 6.0 { return p + (q - p) * 6 * t }
        if t < 0.5 { return q }
        if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6 }
        return p
    }

    @inline(__always) static func hslToRGB(_ h: Float, _ s: Float, _ l: Float) -> (Float, Float, Float) {
        if s <= 0 { return (l, l, l) }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        let hk = h / 360
        return (hue2rgb(p, q, hk + 1.0 / 3.0), hue2rgb(p, q, hk), hue2rgb(p, q, hk - 1.0 / 3.0))
    }

    // MARK: Cubo principal

    static func cubeData(for a: Adjustments) -> Data {
        let n = dimension
        let tone = Tone(contrast: Float(a.contrast / 100), shadows: Float(a.shadows / 100),
                        highlights: Float(a.highlights / 100), whites: Float(a.whites / 100),
                        blacks: Float(a.blacks / 100), dehaze: Float(a.dehaze / 100))
        let toneActive = tone.contrast != 0 || tone.shadows != 0 || tone.highlights != 0
            || tone.whites != 0 || tone.blacks != 0 || tone.dehaze != 0

        let lutSize = 1024
        let toneLUT: [Float] = (0..<lutSize).map { toneValue(Float($0) / Float(lutSize - 1), tone) }

        let rgbLUT = a.curves.rgb.lut(size: lutSize)
        func combined(_ c: ToneCurve) -> [Float] {
            let ch = c.lut(size: lutSize)
            return rgbLUT.map { lookup(ch, $0) }
        }
        let curveR = combined(a.curves.r)
        let curveG = combined(a.curves.g)
        let curveB = combined(a.curves.b)
        let curvesActive = !a.curves.isIdentity

        let tw = Float(a.temperature / 100)
        let tn = Float(a.tint / 100)
        let gainR = 1 + 0.22 * tw
        let gainB = 1 - 0.22 * tw
        let gainG = 1 - 0.12 * tn
        let wbActive = tw != 0 || tn != 0

        let vib = Float(a.vibrance / 100)
        let satBase = Float(a.saturation / 100) + (a.dehaze > 0 ? Float(a.dehaze / 100) * 0.18 : 0)
        let satActive = vib != 0 || satBase != 0

        let hslActive = a.hsl.contains { !$0.isZero }
        let bands = HSLBand.allCases.map { Float($0.centerHue) }
        let hueS = a.hsl.map { Float($0.hue / 100) * 30 }
        let satS = a.hsl.map { Float($0.sat / 100) }
        let lumS = a.hsl.map { Float($0.lum / 100) * 0.25 }
        let halfWidth: Float = 40

        var out = [Float](repeating: 0, count: n * n * n * 4)
        let inv = 1 / Float(n - 1)
        var idx = 0
        for bi in 0..<n {
            for gi in 0..<n {
                for ri in 0..<n {
                    var r = Float(ri) * inv
                    var g = Float(gi) * inv
                    var b = Float(bi) * inv

                    if wbActive { r *= gainR; g *= gainG; b *= gainB }
                    if toneActive {
                        r = lookup(toneLUT, r); g = lookup(toneLUT, g); b = lookup(toneLUT, b)
                    }
                    if satActive {
                        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                        var f = 1 + satBase
                        if vib != 0 {
                            let mx = max(r, max(g, b)), mn = min(r, min(g, b))
                            let cur = mx > 0.0001 ? (mx - mn) / mx : 0
                            f += vib * (1 - cur) * (1 - cur) * 1.2
                        }
                        f = max(f, 0)
                        r = luma + (r - luma) * f
                        g = luma + (g - luma) * f
                        b = luma + (b - luma) * f
                    }
                    if hslActive {
                        r = clamp01(r); g = clamp01(g); b = clamp01(b)
                        var (h, s, l) = rgbToHSL(r, g, b)
                        if s > 0.01 {
                            let sw = smoothstep(0.02, 0.15, s)
                            var dh: Float = 0, ds: Float = 0, dl: Float = 0
                            for k in 0..<8 {
                                var d = abs(h - bands[k])
                                if d > 180 { d = 360 - d }
                                if d >= halfWidth { continue }
                                let w = 0.5 * (1 + cosf(Float.pi * d / halfWidth)) * sw
                                dh += w * hueS[k]
                                ds += w * satS[k]
                                dl += w * lumS[k]
                            }
                            h += dh
                            h = h.truncatingRemainder(dividingBy: 360)
                            if h < 0 { h += 360 }
                            s = clamp01(s * (1 + ds))
                            l = clamp01(l + dl)
                            (r, g, b) = hslToRGB(h, s, l)
                        }
                    }
                    if curvesActive {
                        r = lookup(curveR, r); g = lookup(curveG, g); b = lookup(curveB, b)
                    }
                    out[idx] = clamp01(r)
                    out[idx + 1] = clamp01(g)
                    out[idx + 2] = clamp01(b)
                    out[idx + 3] = 1
                    idx += 4
                }
            }
        }
        return out.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    // MARK: Cubo de faixa de luminância (saída = máscara)

    static func lumaRangeCubeData(low: Double, high: Double, smooth: Double, dimension n: Int = 33) -> Data {
        let lo = Float(low), hi = Float(high), sm = Float(max(smooth, 0.0001))
        var out = [Float](repeating: 0, count: n * n * n * 4)
        let inv = 1 / Float(n - 1)
        var idx = 0
        for bi in 0..<n {
            for gi in 0..<n {
                for ri in 0..<n {
                    let r = Float(ri) * inv, g = Float(gi) * inv, b = Float(bi) * inv
                    let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
                    let m = smoothstep(lo - sm, lo, luma) * (1 - smoothstep(hi, hi + sm, luma))
                    // O cubo é lido como sRGB codificado e convertido para linear: pré-codificamos
                    // para que a máscara chegue ao pipeline exatamente com o valor `m`.
                    let v = srgbEncode(m)
                    out[idx] = v; out[idx + 1] = v; out[idx + 2] = v; out[idx + 3] = 1
                    idx += 4
                }
            }
        }
        return out.withUnsafeBufferPointer { Data(buffer: $0) }
    }
}
