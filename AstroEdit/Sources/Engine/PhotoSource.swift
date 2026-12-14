import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

struct UncheckedBox<T>: @unchecked Sendable {
    let value: T
}

/// Origem da foto: JPEG/HEIC/PNG ou RAW (DNG, ProRAW, CR3, NEF, ARW…), decodificada com Core Image.
final class PhotoSource: @unchecked Sendable {
    let data: Data
    let isRAW: Bool

    init(data: Data, isRAW: Bool) {
        self.data = data
        self.isRAW = isRAW
    }

    /// Imagem com origem em (0,0). `maxDimension` nil = resolução total.
    func image(maxDimension: CGFloat?) -> CIImage? {
        var result: CIImage?
        if isRAW, let raw = CIRAWFilter(imageData: data, identifierHint: nil) {
            if let maxDim = maxDimension {
                let native = raw.nativeSize
                let longest = max(native.width, native.height)
                if longest > maxDim, longest > 0 {
                    raw.scaleFactor = Float(maxDim / longest)
                }
            }
            result = raw.outputImage
        } else {
            guard var ci = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
            if let maxDim = maxDimension {
                let longest = max(ci.extent.width, ci.extent.height)
                if longest > maxDim, longest > 0 {
                    let f = CIFilter.lanczosScaleTransform()
                    f.inputImage = ci
                    f.scale = Float(maxDim / longest)
                    f.aspectRatio = 1
                    if let o = f.outputImage { ci = o }
                }
            }
            result = ci
        }
        guard let img = result else { return nil }
        let e = img.extent
        guard e.width > 1, e.height > 1, e.width.isFinite, e.height.isFinite else { return nil }
        return img.transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
    }
}
