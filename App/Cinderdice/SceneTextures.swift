import SpriteKit

/// Small textures for the SpriteKit scenes (F5-122), drawn once with CoreGraphics: a soft dot for particles, a radial
/// glow, the painting's side fade, a dark bottom fade and a vignette. All white or black, to be tinted per use.
enum SceneTextures {
    /// Draws into a bitmap of `width`×`height` pixels (origin bottom-left) and makes a texture of it.
    private static func make(_ width: Int, _ height: Int, _ draw: (CGContext, CGRect) -> Void) -> SKTexture {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return SKTexture()
        }
        draw(context, CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { return SKTexture() }
        return SKTexture(cgImage: image)
    }

    private static func gradient(_ stops: [(CGFloat, CGFloat, CGFloat)]) -> CGGradient? {
        // (grey, alpha, location)
        let colors = stops.map { CGColor(gray: $0.0, alpha: $0.1) } as CFArray
        return CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors, locations: stops.map(\.2))
    }

    /// A soft round particle.
    static let dot: SKTexture = make(16, 16) { context, rect in
        guard let g = gradient([(1, 1, 0), (1, 0.9, 0.45), (1, 0, 1)]) else { return }
        context.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                   endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: rect.width / 2, options: [])
    }

    /// White in the middle, fading to clear at the edge: glow and fog.
    static let radial: SKTexture = make(128, 128) { context, rect in
        guard let g = gradient([(1, 1, 0), (1, 0.45, 0.5), (1, 0, 1)]) else { return }
        context.drawRadialGradient(g, startCenter: CGPoint(x: rect.midX, y: rect.midY), startRadius: 0,
                                   endCenter: CGPoint(x: rect.midX, y: rect.midY), endRadius: rect.width / 2, options: [])
    }

    /// A mask: clear at the sides, opaque from 18 % to 82 %.
    static let sideFade: SKTexture = make(256, 4) { context, rect in
        guard let g = gradient([(1, 0, 0), (1, 1, 0.18), (1, 1, 0.82), (1, 0, 1)]) else { return }
        context.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: rect.width, y: 0), options: [])
    }

    /// Black (80 %) at the bottom, clear at the top.
    static let bottomFade: SKTexture = make(4, 256) { context, rect in
        guard let g = gradient([(0, 0.8, 0), (0, 0, 1)]) else { return }
        context.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: rect.height), options: [])
    }

    /// Clear up to 40 % from the middle, then towards black (75 %) at the corners.
    static let vignette: SKTexture = make(256, 256) { context, rect in
        guard let g = gradient([(0, 0, 0), (0, 0, 0.4), (0, 0.75, 1)]) else { return }
        let c = CGPoint(x: rect.midX, y: rect.midY)
        context.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c,
                                   endRadius: hypot(rect.width, rect.height) / 2, options: [.drawsAfterEndLocation])
    }
}
