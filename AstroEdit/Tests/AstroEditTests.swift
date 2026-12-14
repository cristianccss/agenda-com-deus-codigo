import XCTest
import CoreImage
@testable import AstroEdit

final class AstroEditTests: XCTestCase {

    func testIdentityCurveLUT() {
        let lut = ToneCurve().lut(size: 256)
        XCTAssertEqual(lut.first!, 0, accuracy: 0.001)
        XCTAssertEqual(lut.last!, 1, accuracy: 0.001)
        XCTAssertEqual(lut[128], 128.0 / 255.0, accuracy: 0.01)
    }

    func testCurveHitsControlPoints() {
        let c = ToneCurve.through([(0, 0), (0.5, 0.7), (1, 1)])
        let lut = c.lut(size: 1001)
        XCTAssertEqual(lut[500], 0.7, accuracy: 0.01)
    }

    func testCurveIsMonotone() {
        let c = ToneCurve.through([(0, 0), (0.25, 0.1), (0.5, 0.6), (0.75, 0.62), (1, 1)])
        let lut = c.lut(size: 512)
        for i in 1..<lut.count { XCTAssertGreaterThanOrEqual(lut[i], lut[i - 1] - 1e-6) }
    }

    func testIdentityAdjustmentsMakeIdentityCube() {
        XCTAssertTrue(Adjustments().isIdentity)
        let n = CubeBuilder.dimension
        let data = CubeBuilder.cubeData(for: Adjustments())
        XCTAssertEqual(data.count, n * n * n * 4 * MemoryLayout<Float>.size)
        let floats = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        // Entrada (r=1/3, g=2/3, b=1) deve sair igual.
        let ri = (n - 1) / 3, gi = 2 * (n - 1) / 3, bi = n - 1
        let idx = ((bi * n + gi) * n + ri) * 4
        XCTAssertEqual(floats[idx], Float(ri) / Float(n - 1), accuracy: 0.002)
        XCTAssertEqual(floats[idx + 1], Float(gi) / Float(n - 1), accuracy: 0.002)
        XCTAssertEqual(floats[idx + 2], Float(bi) / Float(n - 1), accuracy: 0.002)
    }

    func testOrangeSaturationRaisesOrangeChroma() {
        var a = Adjustments()
        a.hsl[HSLBand.orange.rawValue].sat = 60
        let n = CubeBuilder.dimension
        let floats = CubeBuilder.cubeData(for: a).withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        // laranja moderado: (0.8, 0.5, 0.3)
        let ri = Int(0.8 * Float(n - 1)), gi = Int(0.5 * Float(n - 1)), bi = Int(0.3 * Float(n - 1))
        let idx = ((bi * n + gi) * n + ri) * 4
        let inChroma = Float(ri - bi) / Float(n - 1)
        let outChroma = floats[idx] - floats[idx + 2]
        XCTAssertGreaterThan(outChroma, inChroma)
    }

    func testScalingToZeroIsIdentity() {
        let a = PhotoAnalysis.fallback
        for p in Presets.all {
            let s = p.build(a).scaled(0)
            XCTAssertTrue(s.global.isIdentity, p.id)
            for m in s.masks { XCTAssertTrue(m.adjustments.isIdentity, "\(p.id)/\(m.name)") }
        }
    }

    func testPresetsBuildAndRenderOnSyntheticImage() {
        let engine = RenderEngine()
        let base = CIImage(color: CIColor(red: 0.1, green: 0.12, blue: 0.2)).cropped(to: CGRect(x: 0, y: 0, width: 240, height: 160))
        let a = PhotoAnalysis.fallback
        for p in Presets.all {
            let out = engine.render(state: p.build(a), source: base)
            XCTAssertNotNil(engine.cgImage(from: out), p.id)
        }
    }

    func testAnalysisFindsHorizonOnSyntheticNightScene() {
        // céu 40% de luminância, solo escuro a partir de 70% da altura
        let w = 200, h = 120
        var px = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h { for x in 0..<w {
            let sky = y < Int(Double(h) * 0.7)
            let v: UInt8 = sky ? 110 : 8
            let i = (y * w + x) * 4
            px[i] = v; px[i + 1] = v; px[i + 2] = v; px[i + 3] = 255
        } }
        let provider = CGDataProvider(data: Data(px) as CFData)!
        let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let ana = ImageAnalysis.analyze(CIImage(cgImage: cg), context: CIContext())
        XCTAssertEqual(ana.horizon, 0.7, accuracy: 0.06)
    }
}
