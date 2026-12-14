import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics

struct MilkyWayGeometry: Hashable {
    var center: CGPoint     // normalizado (topo-esquerdo)
    var angle: Double       // radianos, sentido horário na tela
    var radiusX: Double     // normalizado pela largura
    var radiusY: Double
}

struct PhotoAnalysis {
    var horizon: Double          // y normalizado (0 = topo)
    var brightCenter: CGPoint    // ponto mais brilhante (sol / lua / brilho de nuvens)
    var milkyWay: MilkyWayGeometry?

    static let fallback = PhotoAnalysis(horizon: 0.62, brightCenter: CGPoint(x: 0.5, y: 0.35), milkyWay: nil)
}

/// Análise heurística (sem IA): linha do horizonte, ponto mais brilhante e eixo da Via Láctea.
enum ImageAnalysis {
    static func analyze(_ image: CIImage, context: CIContext) -> PhotoAnalysis {
        let ext = image.extent
        guard ext.width > 8, ext.height > 8 else { return .fallback }

        let w = 128
        let scale = CGFloat(w) / ext.width
        let h = max(8, Int((ext.height * scale).rounded()))

        let f = CIFilter.lanczosScaleTransform()
        f.inputImage = image
        f.scale = Float(scale)
        f.aspectRatio = 1
        guard let scaled = f.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: w, height: h)),
              let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return .fallback }

        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { ptr in
            if let base = ptr.baseAddress {
                context.render(scaled, toBitmap: base, rowBytes: w * 4,
                               bounds: CGRect(x: 0, y: 0, width: w, height: h),
                               format: .RGBA8, colorSpace: srgb)
            }
        }

        var luma = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            let r = Float(px[i * 4]), g = Float(px[i * 4 + 1]), b = Float(px[i * 4 + 2])
            luma[i] = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
        }

        // --- Horizonte: maior queda de luminância média entre linhas ---
        var rowMean = [Float](repeating: 0, count: h)
        for y in 0..<h {
            var s: Float = 0
            for x in 0..<w { s += luma[y * w + x] }
            rowMean[y] = s / Float(w)
        }
        let win = max(2, h / 40)
        var horizonRow = Int(Double(h) * PhotoAnalysis.fallback.horizon)
        var bestDrop: Float = 0
        let yStart = max(win, Int(Double(h) * 0.15))
        let yEnd = min(h - win, Int(Double(h) * 0.97))
        if yEnd > yStart {
            for y in yStart..<yEnd {
                var a: Float = 0, b: Float = 0
                for k in 1...win { a += rowMean[y - k]; b += rowMean[y + k - 1] }
                let drop = (a - b) / Float(win)
                if drop > bestDrop { bestDrop = drop; horizonRow = y }
            }
        }
        let horizon = bestDrop > 0.015 ? Double(horizonRow) / Double(h) : PhotoAnalysis.fallback.horizon

        // --- Desfoque simples (caixa 5×5) ---
        var blur = [Float](repeating: 0, count: w * h)
        let rad = 2
        for y in 0..<h {
            for x in 0..<w {
                var s: Float = 0, c: Float = 0
                for dy in -rad...rad {
                    let yy = y + dy
                    if yy < 0 || yy >= h { continue }
                    for dx in -rad...rad {
                        let xx = x + dx
                        if xx < 0 || xx >= w { continue }
                        s += luma[yy * w + xx]; c += 1
                    }
                }
                blur[y * w + x] = s / c
            }
        }

        // --- Ponto mais brilhante (ignora os 8% inferiores) ---
        var bestV: Float = -1
        var bx = w / 2, by = h / 3
        for y in 0..<Int(Double(h) * 0.92) {
            for x in 0..<w where blur[y * w + x] > bestV {
                bestV = blur[y * w + x]; bx = x; by = y
            }
        }
        let bright = CGPoint(x: (Double(bx) + 0.5) / Double(w), y: (Double(by) + 0.5) / Double(h))

        // --- Via Láctea: PCA dos pixels mais brilhantes do céu ---
        var milky: MilkyWayGeometry?
        let skyRows = Int(horizon * Double(h)) - 2
        if skyRows >= 12 {
            var vals: [Float] = []
            vals.reserveCapacity(skyRows * w)
            for y in 0..<skyRows { for x in 0..<w { vals.append(blur[y * w + x]) } }
            let sorted = vals.sorted()
            let thr = sorted[Int(Float(sorted.count - 1) * 0.88)]
            let median = sorted[sorted.count / 2]
            if thr > median * 1.12 + 0.002 {
                var sw: Double = 0, sx: Double = 0, sy: Double = 0
                for y in 0..<skyRows {
                    for x in 0..<w {
                        let v = blur[y * w + x]
                        if v > thr {
                            let wt = Double(v - thr)
                            sw += wt; sx += wt * Double(x); sy += wt * Double(y)
                        }
                    }
                }
                if sw > 0 {
                    let cx = sx / sw, cy = sy / sw
                    var sxx = 0.0, syy = 0.0, sxy = 0.0
                    for y in 0..<skyRows {
                        for x in 0..<w {
                            let v = blur[y * w + x]
                            if v > thr {
                                let wt = Double(v - thr)
                                let dx = Double(x) - cx, dy = Double(y) - cy
                                sxx += wt * dx * dx; syy += wt * dy * dy; sxy += wt * dx * dy
                            }
                        }
                    }
                    sxx /= sw; syy /= sw; sxy /= sw
                    let tr = (sxx + syy) / 2
                    let disc = (((sxx - syy) / 2) * ((sxx - syy) / 2) + sxy * sxy).squareRoot()
                    let l1 = tr + disc, l2 = max(tr - disc, 0)
                    let angle = 0.5 * atan2(2 * sxy, sxx - syy)
                    let rx = min(max(2.0 * l1.squareRoot() / Double(w), 0.14), 0.85)
                    let ry = min(max(2.0 * l2.squareRoot() / Double(w), 0.05), 0.30)
                    milky = MilkyWayGeometry(
                        center: CGPoint(x: (cx + 0.5) / Double(w), y: (cy + 0.5) / Double(h)),
                        angle: angle, radiusX: rx, radiusY: ry)
                }
            }
        }

        return PhotoAnalysis(horizon: min(max(horizon, 0.1), 0.95), brightCenter: bright, milkyWay: milky)
    }
}
