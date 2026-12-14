import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreGraphics
import Vision
import ImageIO

/// Pipeline de render: global → máscaras (cada uma com seus ajustes) → overlay opcional.
final class RenderEngine: @unchecked Sendable {
    let context: CIContext
    private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
    private let lock = NSLock()
    private var cubeCache: [Adjustments: Data] = [:]
    private var cubeOrder: [Adjustments] = []
    private var lumaCache: [String: Data] = [:]
    private var subjectMatte: CIImage?

    init() {
        context = CIContext(options: [.useSoftwareRenderer: false])
    }

    // MARK: Render

    func render(state: EditState, source: CIImage, overlayMaskID: UUID? = nil) -> CIImage {
        let extent = source.extent
        var current = applyAdjustments(state.global, to: source)
        let graded = current
        var lastMatte: CIImage?
        var overlayMatte: CIImage?

        for mask in state.masks {
            var matte = makeMatte(mask, extent: extent, reference: graded)
            if mask.intersect, let prev = lastMatte {
                let f = CIFilter.multiplyCompositing()
                f.inputImage = matte
                f.backgroundImage = prev
                if let o = f.outputImage { matte = o.cropped(to: extent) }
            }
            lastMatte = matte
            if mask.id == overlayMaskID { overlayMatte = matte }
            guard mask.enabled, !mask.adjustments.isIdentity else { continue }
            let adjusted = applyAdjustments(mask.adjustments, to: current)
            current = blend(adjusted, over: current, matte: matte, extent: extent)
        }
        if let m = overlayMatte { current = overlay(matte: m, on: current, extent: extent) }
        return current.cropped(to: extent)
    }

    func cgImage(from image: CIImage) -> CGImage? {
        context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: srgb)
    }

    func jpegData(from image: CIImage, quality: Double = 0.96) -> Data? {
        let key = kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption
        return context.jpegRepresentation(of: image, colorSpace: srgb, options: [key: quality])
    }

    // MARK: Ajustes

    func applyAdjustments(_ a: Adjustments, to image: CIImage) -> CIImage {
        if a.isIdentity { return image }
        let extent = image.extent
        var img = image
        if abs(a.exposure) > 0.001 {
            let f = CIFilter.exposureAdjust()
            f.inputImage = img
            f.ev = Float(a.exposure)
            if let o = f.outputImage { img = o }
        }
        if a.needsCube {
            let f = CIFilter.colorCubeWithColorSpace()
            f.inputImage = img
            f.cubeDimension = Float(CubeBuilder.dimension)
            f.cubeData = cube(for: a)
            f.colorSpace = srgb
            if let o = f.outputImage { img = o }
        }
        if a.clarity > 0.5 {
            let f = CIFilter.unsharpMask()
            f.inputImage = img
            f.radius = Float(max(extent.width, extent.height) * 0.012)
            f.intensity = Float(a.clarity / 100 * 0.9)
            if let o = f.outputImage { img = o.cropped(to: extent) }
        }
        return img
    }

    private func cube(for a: Adjustments) -> Data {
        let key = a.cubeKey
        lock.lock()
        if let d = cubeCache[key] { lock.unlock(); return d }
        lock.unlock()
        let d = CubeBuilder.cubeData(for: key)
        lock.lock()
        cubeCache[key] = d
        cubeOrder.append(key)
        if cubeOrder.count > 24 {
            let old = cubeOrder.removeFirst()
            cubeCache.removeValue(forKey: old)
        }
        lock.unlock()
        return d
    }

    private func lumaCube(low: Double, high: Double, smooth: Double) -> Data {
        let key = String(format: "%.3f-%.3f-%.3f", low, high, smooth)
        lock.lock()
        if let d = lumaCache[key] { lock.unlock(); return d }
        lock.unlock()
        let d = CubeBuilder.lumaRangeCubeData(low: low, high: high, smooth: smooth)
        lock.lock()
        if lumaCache.count > 40 { lumaCache.removeAll() }
        lumaCache[key] = d
        lock.unlock()
        return d
    }

    private func blend(_ adjusted: CIImage, over base: CIImage, matte: CIImage, extent: CGRect) -> CIImage {
        let f = CIFilter.blendWithMask()
        f.inputImage = adjusted
        f.backgroundImage = base
        f.maskImage = matte
        return (f.outputImage ?? adjusted).cropped(to: extent)
    }

    private func overlay(matte: CIImage, on image: CIImage, extent: CGRect) -> CIImage {
        let red = CIImage(color: CIColor(red: 1, green: 0.1, blue: 0.1)).cropped(to: extent)
        let scaled = matte.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 0.6, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: 0.6, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: 0.6, w: 0)
        ])
        return blend(red, over: image, matte: scaled, extent: extent)
    }

    // MARK: Máscaras

    private func black(_ extent: CGRect) -> CIImage {
        CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: extent)
    }

    func makeMatte(_ m: MaskLayer, extent: CGRect, reference: CIImage) -> CIImage {
        var matte: CIImage
        switch m.kind {
        case .linear, .sky: matte = linearMatte(m, extent)
        case .radial, .milkyWay: matte = radialMatte(m, extent)
        case .luminance: matte = lumaMatte(m, reference, extent)
        case .brush: matte = brushMatte(m, extent)
        case .subject: matte = subjectMatteImage(extent) ?? black(extent)
        }
        if m.invert {
            let f = CIFilter.colorInvert()
            f.inputImage = matte
            if let o = f.outputImage { matte = o }
        }
        return matte.cropped(to: extent)
    }

    private func linearMatte(_ m: MaskLayer, _ extent: CGRect) -> CIImage {
        let W = extent.width, H = extent.height
        var a = CGPoint(x: m.p0.x * W, y: (1 - m.p0.y) * H)
        let b = CGPoint(x: m.p1.x * W, y: (1 - m.p1.y) * H)
        if hypot(a.x - b.x, a.y - b.y) < 2 { a.y += 2 }
        let f = CIFilter.linearGradient()
        f.point0 = a
        f.point1 = b
        f.color0 = CIColor(red: 1, green: 1, blue: 1)
        f.color1 = CIColor(red: 0, green: 0, blue: 0)
        return (f.outputImage ?? black(extent)).cropped(to: extent)
    }

    private func radialMatte(_ m: MaskLayer, _ extent: CGRect) -> CIImage {
        let W = extent.width, H = extent.height
        let f = CIFilter.radialGradient()
        f.center = .zero
        f.radius0 = Float(max(0, 1 - m.feather))
        f.radius1 = 1
        f.color0 = CIColor(red: 1, green: 1, blue: 1)
        f.color1 = CIColor(red: 0, green: 0, blue: 0)
        guard let g = f.outputImage else { return black(extent) }
        var t = CGAffineTransform(scaleX: max(1, m.radiusX * W), y: max(1, m.radiusY * W))
        t = t.concatenating(CGAffineTransform(rotationAngle: CGFloat(-m.angle)))
        t = t.concatenating(CGAffineTransform(translationX: m.center.x * W, y: (1 - m.center.y) * H))
        return g.transformed(by: t).cropped(to: extent)
    }

    private func lumaMatte(_ m: MaskLayer, _ reference: CIImage, _ extent: CGRect) -> CIImage {
        let f = CIFilter.colorCubeWithColorSpace()
        f.inputImage = reference
        f.cubeDimension = 33
        f.cubeData = lumaCube(low: m.lumLow, high: m.lumHigh, smooth: m.lumSmooth)
        f.colorSpace = srgb
        return (f.outputImage ?? black(extent)).cropped(to: extent)
    }

    private func brushMatte(_ m: MaskLayer, _ extent: CGRect) -> CIImage {
        guard !m.strokes.isEmpty else { return black(extent) }
        let maxSide: CGFloat = 1024
        let scale = min(1, maxSide / max(extent.width, extent.height))
        let w = max(2, Int(extent.width * scale)), h = max(2, Int(extent.height * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return black(extent) }
        ctx.setFillColor(gray: 0, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        var maxSize = 0.0
        for s in m.strokes {
            maxSize = max(maxSize, s.size)
            let lw = max(1, CGFloat(s.size) * CGFloat(w))
            let gray: CGFloat = s.erase ? 0 : 1
            ctx.setStrokeColor(gray: gray, alpha: 1)
            ctx.setFillColor(gray: gray, alpha: 1)
            ctx.setLineWidth(lw)
            let pts = s.points.map { CGPoint(x: $0.x * CGFloat(w), y: (1 - $0.y) * CGFloat(h)) }
            if pts.count == 1, let p = pts.first {
                ctx.fillEllipse(in: CGRect(x: p.x - lw / 2, y: p.y - lw / 2, width: lw, height: lw))
            } else if let first = pts.first {
                ctx.beginPath()
                ctx.move(to: first)
                for p in pts.dropFirst() { ctx.addLine(to: p) }
                ctx.strokePath()
            }
        }
        guard let cg = ctx.makeImage() else { return black(extent) }
        var ci = CIImage(cgImage: cg, options: [.colorSpace: NSNull()])
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        let radius = m.feather * maxSize * Double(w) * 0.5
        if radius > 0.5 {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = ci.clampedToExtent()
            blur.radius = Float(radius)
            if let o = blur.outputImage { ci = o.cropped(to: rect) }
        }
        ci = ci.transformed(by: CGAffineTransform(scaleX: extent.width / CGFloat(w), y: extent.height / CGFloat(h)))
        return ci.cropped(to: extent)
    }

    // MARK: Sujeito (Vision, iOS 17+)

    var hasSubjectMatte: Bool {
        lock.lock(); defer { lock.unlock() }
        return subjectMatte != nil
    }

    func resetPhoto() {
        lock.lock()
        subjectMatte = nil
        lock.unlock()
    }

    func computeSubjectMatte(for image: CIImage) {
        let handler = VNImageRequestHandler(ciImage: image, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([request])
            guard let obs = request.results?.first else { return }
            let buffer = try obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler)
            let ci = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
            lock.lock()
            subjectMatte = ci
            lock.unlock()
        } catch {
            // Sem máscara (simulador sem Neural Engine, imagem sem sujeito…): fica vazia.
        }
    }

    private func subjectMatteImage(_ extent: CGRect) -> CIImage? {
        lock.lock()
        let m = subjectMatte
        lock.unlock()
        guard let m, m.extent.width > 0, m.extent.height > 0 else { return nil }
        let s = CGAffineTransform(scaleX: extent.width / m.extent.width, y: extent.height / m.extent.height)
        let t = CGAffineTransform(translationX: -m.extent.origin.x * s.a, y: -m.extent.origin.y * s.d)
        return m.transformed(by: s.concatenating(t)).cropped(to: extent)
    }
}
