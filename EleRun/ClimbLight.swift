import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// The light the trail throws on the mountain, drawn once per session, colorway and size.
/// `ClimbLight` in the asset catalog decides where it lands; the scene screens it onto the rock.
enum ClimbLight {
    /// Everything the light depends on. The colors are the palette's.
    struct Recipe: Hashable, Sendable {
        var lighting: ClimbLighting
        var warmUp, walk, jog: UInt32
        /// Pixels across.
        var width: Int

        func hex(_ tint: ClimbStretch.Tint) -> UInt32 {
            switch tint {
            case .white: 0xFFFFFF
            case .warmUp: warmUp
            case .walk: walk
            case .jog: jog
            }
        }
    }

    // The pictures and colors are all sRGB, and the design blends sRGB values as they are.
    private static let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(),
                                                     .cacheIntermediates: false])
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    static func image(_ recipe: Recipe, trail: ClimbTrail = .shared) async -> CGImage? {
        guard let mask = UIImage(named: "ClimbLight")?.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) { render(recipe, mask: mask, trail: trail) }.value
    }

    /// Opaque, on black: ready to screen onto the mountain.
    static func render(_ recipe: Recipe, mask: CGImage, trail: ClimbTrail) -> CGImage? {
        let scale = Double(recipe.width) / trail.space[0]
        let size = CGRect(x: 0, y: 0, width: Double(recipe.width), height: (trail.space[1] * scale).rounded())
        // The strokes are blurred, so they can be drawn smaller.
        let strokeScale = min(scale, 1.5)
        let enlarge = CGAffineTransform(scaleX: size.width / (trail.space[0] * strokeScale).rounded(),
                                        y: size.height / (trail.space[1] * strokeScale).rounded())
        var light = CIImage(color: .clear).cropped(to: size)
        for pass in trail.passes {
            guard let strokes = strokes(recipe, pass: pass, scale: strokeScale, trail: trail) else { return nil }
            let layer = strokes.clampedToExtent()
                .applyingGaussianBlur(sigma: pass.blur * strokeScale)
                .cropped(to: strokes.extent)
                .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: pass.opacity)])
                .transformed(by: enlarge)
            light = layer.composited(over: light)
        }
        let black = CIImage(color: .black).cropped(to: size)
        let landing = CIImage(cgImage: mask)
            .transformed(by: CGAffineTransform(scaleX: size.width / Double(mask.width), y: size.width / Double(mask.width)))
        // The picture starts at the top; Core Image counts from the bottom.
        let masked = light.composited(over: black).applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: black,
            kCIInputMaskImageKey: landing.transformed(by: CGAffineTransform(translationX: 0, y: size.height - landing.extent.height))
        ]).cropped(to: size)
        let bloom = masked.clampedToExtent().applyingGaussianBlur(sigma: trail.bloom.blur * scale).cropped(to: size)
        let dim = CIVector(x: trail.bloom.opacity, y: 0, z: 0, w: 0)
        let result = bloom.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": dim, "inputGVector": CIVector(x: 0, y: dim.x, z: 0, w: 0), "inputBVector": CIVector(x: 0, y: 0, z: dim.x, w: 0)
        ]).applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: masked])
        return context.createCGImage(result, from: size, format: .RGBA8, colorSpace: sRGB)
    }

    private static func strokes(_ recipe: Recipe, pass: ClimbTrail.Pass, scale: Double, trail: ClimbTrail) -> CIImage? {
        let width = Int((trail.space[0] * scale).rounded()), height = Int((trail.space[1] * scale).rounded())
        guard let canvas = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        canvas.translateBy(x: 0, y: Double(height))
        canvas.scaleBy(x: scale, y: -scale)
        canvas.setLineCap(.round)
        func draw(_ points: ArraySlice<CGPoint>, _ stretch: ClimbStretch) {
            let hex = recipe.hex(stretch.tint)
            func channel(_ shift: UInt32) -> CGFloat { CGFloat((hex >> shift) & 255) / 255 * stretch.strength }
            canvas.setStrokeColor(CGColor(colorSpace: sRGB, components: [channel(16), channel(8), channel(0), 1])!)
            for (start, end) in zip(points, points.dropFirst()) {
                canvas.setLineWidth(trail.lightWidth(at: (start.y + end.y) / 2) * pass.width)
                canvas.move(to: start)
                canvas.addLine(to: end)
                canvas.strokePath()
            }
        }
        draw(trail.lead[...], recipe.lighting.lead)
        let last = Double(trail.trail.count - 1)
        for stretch in recipe.lighting.stretches {
            draw(trail.trail[Int((stretch.from * last).rounded())...Int((stretch.to * last).rounded())], stretch)
        }
        return canvas.makeImage().map { CIImage(cgImage: $0) }
    }

    /// The whole scene without the number, blurred by 12: what Today shows behind its cards once
    /// it's scrolled. Drawn once, so scrolling never blurs the screen frame by frame.
    static func blurred(sky: UIImage, mountain: UIImage, light: CGImage, blur: Double = 12,
                        trail: ClimbTrail = .shared) async -> CGImage? {
        guard let sky = sky.cgImage, let mountain = mountain.cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let size = CGRect(x: 0, y: 0, width: trail.space[0], height: trail.space[1])
            func place(_ image: CGImage) -> CIImage {
                let scale = size.width / Double(image.width)
                let image = CIImage(cgImage: image).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                return image.transformed(by: CGAffineTransform(translationX: 0, y: size.height - image.extent.height))
            }
            let picture = place(mountain).composited(over: place(sky)).composited(over: CIImage(color: .black).cropped(to: size))
            let scene = place(light).applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: picture])
                .cropped(to: size).clampedToExtent().applyingGaussianBlur(sigma: blur)
            return context.createCGImage(scene, from: size, format: .RGBA8, colorSpace: sRGB)
        }.value
    }
}
