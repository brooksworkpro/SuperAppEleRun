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
        // Keep the rock's original light and add a thin, uninterrupted centerline.
        let output = line(recipe, trail: trail, size: size, scale: scale).map {
            $0.applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: result])
        } ?? result
        return context.createCGImage(output, from: size, format: .RGBA8, colorSpace: sRGB)
    }

    /// The same mapped geometry drives the glow, the phase colors and the moving point.
    /// Draw fractional ends so even a short interval survives on a compact phone.
    private static func line(_ recipe: Recipe, trail: ClimbTrail, size: CGRect, scale: CGFloat) -> CIImage? {
        guard let canvas = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                     bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        canvas.setFillColor(gray: 0, alpha: 1)
        canvas.fill(size)
        canvas.translateBy(x: 0, y: size.height)
        canvas.scaleBy(x: scale, y: -scale)
        canvas.setLineJoin(.round)
        canvas.setLineCap(.round)
        let last = Double(trail.trail.count - 1)
        for stretch in recipe.lighting.stretches {
            let path = CGMutablePath()
            path.move(to: trail.point(at: stretch.from))
            let start = Int(stretch.from * last) + 1
            let end = Int((stretch.to * last).rounded(.up))
            if start < end {
                for index in start..<end { path.addLine(to: trail.trail[index]) }
            }
            path.addLine(to: trail.point(at: stretch.to))
            let neutral = stretch.tint == .white
            let hex = recipe.hex(stretch.tint)
            func channel(_ shift: UInt32) -> CGFloat {
                (0.19 + 0.81 * CGFloat((hex >> shift) & 255) / 255) * stretch.strength
            }
            let width = neutral ? 1.05 : 1.6 + 1.35 * (1 - stretch.from)
            canvas.setLineDash(phase: 0, lengths: neutral && recipe.lighting.finish > 0 ? [2, 3] : [])
            canvas.setStrokeColor(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)
            canvas.setLineWidth(width)
            canvas.addPath(path)
            canvas.strokePath()
            if !neutral {
                canvas.setStrokeColor(gray: 1, alpha: 0.45 * stretch.strength)
                canvas.setLineWidth(0.72)
                canvas.addPath(path)
                canvas.strokePath()
            }
        }
        return canvas.makeImage().map { CIImage(cgImage: $0) }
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
        if recipe.lighting.start > 0 {
            draw(trail.trail[...Int((recipe.lighting.start * last).rounded())], recipe.lighting.lead)
        }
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
