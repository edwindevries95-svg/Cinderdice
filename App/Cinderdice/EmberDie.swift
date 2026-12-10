import SwiftUI

/// The die as a view of its own (start screen, F5-112): square, the cube fills about two thirds of it, the rest is
/// room for its glow and sparks. Stands still with Reduce Motion.
struct EmberDieView: View {
    var size: CGFloat = 150
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, canvasSize in
                EmberDieRenderer(time: time, edge: size * 0.3).draw(in: &context, size: canvasSize)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The die of the start screen (2026-12-10, F5-110): a hollow six-sided cage of antique gold in isometric view. Every
/// visible face is a gold frame with a scale pattern; in its window curved struts hold a medallion with an engraved
/// number (1, 2, 3). Through the windows you see the back edges and a glowing ember core that pulses. Sparks rise
/// around it. Shown on its own by `EmberDieView`, in front of the knight of the start screen.
///
/// Pure drawing code, independent of the main actor (the renderer of `Canvas` may run anywhere). A face is drawn in
/// its own coordinates, 0...100 on both axes, mapped onto the face by an affine transform.
nonisolated struct EmberDieRenderer {
    let time: Double
    /// Half the height of the cube, i.e. the length of one edge in the drawing.
    let edge: CGFloat
    /// Where the middle of the cube is drawn; `nil` is the middle of the canvas.
    var center: CGPoint? = nil
    /// Extra glow, e.g. just after a strike (0 = none).
    var boost: Double = 0

    private static let cos30: CGFloat = 0.8660254
    private static let frameInset: CGFloat = 17     // width of the gold frame of a face
    private static let medallion: CGFloat = 19      // radius of the medallion in the middle of a face

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let pulse = min(1, 0.7 + 0.3 * sin(time * 2 * .pi / 3.2) + boost)   // glow strength, 0.4 ... 1.0
        let bob = CGFloat(sin(time * 2 * .pi / 4.5)) * 3                     // gentle float
        let base = self.center ?? CGPoint(x: size.width / 2, y: size.height / 2)
        let center = CGPoint(x: base.x, y: base.y + bob)

        let e = edge, w = edge * Self.cos30
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x, y: center.y + y) }
        let top = p(0, -e), upperLeft = p(-w, -e / 2), upperRight = p(w, -e / 2), middle = p(0, 0)
        let lowerLeft = p(-w, e / 2), lowerRight = p(w, e / 2), bottom = p(0, e)

        drawSparks(in: context, around: center.x, from: bottom.y)

        var silhouette = Path()
        silhouette.addLines([top, upperRight, lowerRight, bottom, lowerLeft, upperLeft])
        silhouette.closeSubpath()

        // Warm glow behind the die.
        var halo = context
        halo.addFilter(.blur(radius: edge * 0.4))
        halo.fill(silhouette, with: .color(Theme.emberHot.opacity(0.35 + 0.2 * pulse)))

        // The inside: dark, with the back edges of the cage and the ember core. In this view the far corner of the
        // cube lies behind the near one, in the middle; its edges run to the top and the two lower corners.
        context.fill(silhouette, with: .color(Self.rgb(0x0C0705)))
        let back = Gradient(colors: [Self.rgb(0x6B4A1A), Self.rgb(0x2A1A08)])
        for end in [top, lowerLeft, lowerRight] {
            var bar = Path()
            bar.move(to: middle)
            bar.addLine(to: end)
            context.stroke(bar, with: .linearGradient(back, startPoint: middle, endPoint: end),
                           style: StrokeStyle(lineWidth: e * 0.11, lineCap: .butt))
        }
        let coreRadius = e * (0.36 + 0.04 * CGFloat(pulse) + 0.08 * CGFloat(min(boost, 1)))
        context.fill(Path(ellipseIn: CGRect(x: middle.x - coreRadius * 2, y: middle.y - coreRadius * 2,
                                            width: coreRadius * 4, height: coreRadius * 4)),
                     with: .radialGradient(Gradient(colors: [Theme.emberHot.opacity(0.55 * pulse), .clear]),
                                           center: middle, startRadius: 0, endRadius: coreRadius * 2))
        context.fill(Path(ellipseIn: CGRect(x: middle.x - coreRadius, y: middle.y - coreRadius,
                                            width: coreRadius * 2, height: coreRadius * 2)),
                     with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.9, blue: 0.62),
                                                             Theme.emberHot, Self.rgb(0x5A1606)]),
                                           center: middle, startRadius: 0, endRadius: coreRadius))

        // The three visible faces: (corner, end of the first axis, end of the second axis, gold from light to dark,
        // number). Top face lit most, right face least.
        let faces: [(CGPoint, CGPoint, CGPoint, [UInt32], String)] = [
            (upperLeft, top, middle, [0xFFE08A, 0xE0A83A, 0x9A6418], "1"),
            (upperLeft, middle, lowerLeft, [0xE3AA48, 0xAE741E, 0x5E3A0C], "2"),
            (middle, upperRight, bottom, [0xC8923A, 0x8E5A16, 0x4A2C08], "3"),
        ]
        for face in faces {
            var local = context
            local.concatenate(CGAffineTransform(a: (face.1.x - face.0.x) / 100, b: (face.1.y - face.0.y) / 100,
                                                c: (face.2.x - face.0.x) / 100, d: (face.2.y - face.0.y) / 100,
                                                tx: face.0.x, ty: face.0.y))
            drawFace(in: local, gold: Gradient(colors: face.3.map(Self.rgb)), number: face.4, pulse: pulse)
        }
    }

    /// One face in 0...100 coordinates: the frame with scales, the struts, the medallion and its number.
    private func drawFace(in context: GraphicsContext, gold: Gradient, number: String, pulse: Double) {
        let inset = Self.frameInset
        let outer = Path(roundedRect: CGRect(x: 0, y: 0, width: 100, height: 100), cornerRadius: 9)
        let window = CGRect(x: inset, y: inset, width: 100 - 2 * inset, height: 100 - 2 * inset)
        let inner = Path(roundedRect: window, cornerRadius: 5)
        let shading = GraphicsContext.Shading.linearGradient(gold, startPoint: .zero, endPoint: CGPoint(x: 100, y: 100))
        let dark = Self.rgb(0x3A2306)

        // Struts: from each corner of the window a curved arm to the medallion, like filigree.
        let hub = CGPoint(x: 50, y: 50)
        let corners = [CGPoint(x: window.minX, y: window.minY), CGPoint(x: window.maxX, y: window.minY),
                       CGPoint(x: window.maxX, y: window.maxY), CGPoint(x: window.minX, y: window.maxY)]
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % 4]
            var strut = Path()
            strut.move(to: corner)
            strut.addQuadCurve(to: hub, control: CGPoint(x: (corner.x + next.x) / 2 * 0.6 + hub.x * 0.4,
                                                         y: (corner.y + next.y) / 2 * 0.6 + hub.y * 0.4))
            context.stroke(strut, with: .color(dark), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            context.stroke(strut, with: shading, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
        }

        // The frame: the face minus its window.
        var frame = outer
        frame.addPath(inner)
        context.fill(frame, with: shading, style: FillStyle(eoFill: true))
        context.stroke(inner, with: .color(dark), lineWidth: 1.6)
        context.stroke(outer, with: .color(Self.rgb(0xFFE9A8).opacity(0.75)), lineWidth: 1.4)

        // Scale pattern: a row of overlapping scales (small arcs) around the frame, open towards the window.
        let row = inset * 0.5
        let track = CGRect(x: row, y: row, width: 100 - 2 * row, height: 100 - 2 * row)
        var scales = Path()
        var step: CGFloat = 6
        while step <= track.width - 6 {
            // (centre, start angle) per side; each scale is a half circle that bulges away from the window.
            let sides: [(CGPoint, Double)] = [(CGPoint(x: track.minX + step, y: track.minY), 180),
                                              (CGPoint(x: track.minX + step, y: track.maxY), 0),
                                              (CGPoint(x: track.minX, y: track.minY + step), 90),
                                              (CGPoint(x: track.maxX, y: track.minY + step), 270)]
            for (point, start) in sides {
                scales.move(to: CGPoint(x: point.x + 3.2 * cos(start * .pi / 180),
                                        y: point.y + 3.2 * sin(start * .pi / 180)))
                scales.addArc(center: point, radius: 3.2, startAngle: .degrees(start),
                              endAngle: .degrees(start + 180), clockwise: false)
            }
            step += 5
        }
        context.stroke(scales, with: .color(dark.opacity(0.6)), lineWidth: 0.9)

        // Medallion with an engraved number; the number glows faintly with the core behind it.
        let r = Self.medallion
        let disc = Path(ellipseIn: CGRect(x: hub.x - r, y: hub.y - r, width: 2 * r, height: 2 * r))
        context.fill(disc, with: shading)
        context.stroke(disc, with: .color(dark), lineWidth: 1.6)
        context.stroke(Path(ellipseIn: CGRect(x: hub.x - r + 3, y: hub.y - r + 3, width: 2 * r - 6, height: 2 * r - 6)),
                       with: .color(Self.rgb(0xFFE9A8).opacity(0.5)), lineWidth: 0.8)
        let glyph = Text(number).font(.system(size: 28, weight: .heavy, design: .serif))
        context.draw(glyph.foregroundStyle(Self.rgb(0xFFE9A8).opacity(0.6)),
                     at: CGPoint(x: hub.x + 0.8, y: hub.y + 0.8))
        context.draw(glyph.foregroundStyle(Theme.emberDeep.opacity(0.75 + 0.25 * pulse)), at: hub)
    }

    /// Sparks that rise from below the die and fade out.
    private func drawSparks(in context: GraphicsContext, around middleX: CGFloat, from startY: CGFloat) {
        for index in 0..<16 {
            let seed = Self.noise(Double(index))
            let period = 3.5 + 3 * Self.noise(Double(index) + 0.5)
            let phase = (time / period + seed).truncatingRemainder(dividingBy: 1)
            let drift = CGFloat(Self.noise(Double(index) + 0.25) - 0.5) * edge * 2.6
            let x = middleX + drift + CGFloat(sin(time * 0.9 + Double(index))) * 6
            let y = (startY + edge * 0.2) * (1 - CGFloat(phase))
            let alpha = sin(phase * .pi) * 0.85
            let radius = 0.9 + 1.4 * CGFloat(Self.noise(Double(index) + 0.75))
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect.insetBy(dx: -radius * 1.5, dy: -radius * 1.5)),
                         with: .color(Theme.emberHot.opacity(alpha * 0.25)))
            context.fill(Path(ellipseIn: rect), with: .color(Theme.ember.opacity(alpha)))
        }
    }

    /// A fixed pseudo-random number in 0..<1 for a given input (the sparks look the same on every start).
    private static func noise(_ value: Double) -> Double {
        let x = sin(value * 12.9898 + 78.233) * 43758.5453
        return x - x.rounded(.down)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}
