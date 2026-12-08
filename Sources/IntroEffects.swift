import AppKit
import QuartzCore

final class IntroEffects {
    private struct Ribbon {
        let control: [(CGFloat, CGFloat)]
        let start: Double
        let duration: Double
        let glow: CAShapeLayer
        let core: CAShapeLayer
    }

    let layer = CALayer()
    private var ribbons: [Ribbon] = []
    private let sparks: [CALayer]
    private let bloom = CALayer()
    private let flareStreak = CALayer()
    private var size = CGSize.zero
    private var focusCenter = CGPoint.zero

    init() {
        let cyan = CGColor(red: 0.39, green: 0.88, blue: 1.00, alpha: 1)
        let violet = CGColor(red: 0.72, green: 0.58, blue: 1.00, alpha: 1)
        let sakura = CGColor(red: 0.96, green: 0.66, blue: 0.93, alpha: 1)
        let gold = CGColor(red: 1.00, green: 0.84, blue: 0.53, alpha: 1)
        let amber = CGColor(red: 1.00, green: 0.70, blue: 0.42, alpha: 1)
        let palette = [cyan, violet, gold, sakura, amber]

        sparks = (0..<28).map { index in
            let spark = CALayer()
            let tint = palette[index % palette.count]
            spark.backgroundColor = tint
            spark.shadowColor = tint
            spark.shadowOffset = .zero
            spark.shadowRadius = 4.5
            spark.shadowOpacity = 0.85
            return spark
        }

        // Artwork coordinates run downward, so the arcs stay outside the
        // features even when the Orca window crops the picture.
        addRibbon([(0.04, 0.74), (0.51, 0.84), (0.405, 0.09), (0.748, -0.062)],
                  start: 0.20, duration: 2.25, tint: cyan, width: 1.42)
        addRibbon([(1.018, -0.13), (0.82, 0.055), (1.045, 0.465), (0.939, 1.065)],
                  start: 0.72, duration: 2.23, tint: violet, width: 1.2)
        addRibbon([(0.08, 1.015), (0.49, 1.045), (0.61, 0.596), (0.804, 0.59)],
                  start: 1.28, duration: 2.15, tint: gold, width: 1.28)

        sparks.forEach(layer.addSublayer)

        bloom.contents = Self.radialBloomImage()
        layer.addSublayer(bloom)

        flareStreak.contents = Self.horizontalFlareImage()
        layer.addSublayer(flareStreak)
    }

    private func addRibbon(_ pts: [(CGFloat, CGFloat)], start: Double, duration: Double,
                           tint: CGColor, width: CGFloat) {
        let glow = CAShapeLayer()
        glow.fillColor = nil
        glow.strokeColor = tint
        glow.lineWidth = width
        glow.lineCap = .round
        glow.shadowColor = tint
        glow.shadowOffset = .zero
        glow.shadowRadius = 6
        glow.shadowOpacity = 0.62

        let core = CAShapeLayer()
        core.fillColor = nil
        core.strokeColor = CGColor(red: 1, green: 0.99, blue: 1, alpha: 0.80)
        core.lineWidth = width * 0.56
        core.lineCap = .round
        core.shadowColor = tint
        core.shadowOffset = .zero
        core.shadowRadius = 4
        core.shadowOpacity = 0.70

        layer.addSublayer(glow)
        layer.addSublayer(core)
        ribbons.append(Ribbon(control: pts, start: start, duration: duration, glow: glow, core: core))
    }

    private static func radialBloomImage() -> CGImage? {
        let dim = 256
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: dim, height: dim, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let grad = CGGradient(colorsSpace: space, colors: [
                  CGColor(red: 1.00, green: 0.98, blue: 0.95, alpha: 0.95),
                  CGColor(red: 0.74, green: 0.86, blue: 1.00, alpha: 0.46),
                  CGColor(red: 0.76, green: 0.62, blue: 1.00, alpha: 0.18),
                  CGColor(red: 0.38, green: 0.72, blue: 1.00, alpha: 0.0)
              ] as CFArray, locations: [0, 0.24, 0.56, 1.0]) else { return nil }
        let center = CGPoint(x: dim / 2, y: dim / 2)
        ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: CGFloat(dim / 2),
                               options: [.drawsAfterEndLocation])
        return ctx.makeImage()
    }

    private static func horizontalFlareImage() -> CGImage? {
        let width = 768
        let height = 64
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let tint = CGGradient(colorsSpace: space, colors: [
                  CGColor(red: 0.40, green: 0.79, blue: 1, alpha: 0),
                  CGColor(red: 0.43, green: 0.84, blue: 1, alpha: 0.18),
                  CGColor(red: 0.63, green: 0.90, blue: 1, alpha: 0.52),
                  CGColor(red: 1, green: 0.98, blue: 0.93, alpha: 0.93),
                  CGColor(red: 1, green: 0.84, blue: 0.62, alpha: 0.53),
                  CGColor(red: 1, green: 0.79, blue: 0.51, alpha: 0.17),
                  CGColor(red: 1, green: 0.80, blue: 0.57, alpha: 0)
              ] as CFArray, locations: [0.006, 0.17, 0.33, 0.5, 0.66, 0.83, 0.994]),
              let feather = CGGradient(colorsSpace: nil, colors: [
                  CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 0.08),
                  CGColor(gray: 1, alpha: 0.30), CGColor(gray: 1, alpha: 1),
                  CGColor(gray: 1, alpha: 0.30), CGColor(gray: 1, alpha: 0.08),
                  CGColor(gray: 1, alpha: 0)
              ] as CFArray, locations: [0.018, 0.15, 0.34, 0.5, 0.66, 0.85, 0.982]) else { return nil }

        let extend: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        context.drawLinearGradient(tint, start: .zero, end: CGPoint(x: width, y: 0), options: extend)
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(feather, start: .zero, end: CGPoint(x: 0, y: height), options: extend)
        return context.makeImage()
    }

    func resize(_ size: CGSize, artworkFrame: CGRect) {
        self.size = size
        layer.frame = CGRect(origin: .zero, size: size)
        // The coffee rim anchors both the glow and the horizontal flare.
        focusCenter = CGPoint(x: artworkFrame.minX + artworkFrame.width * 0.755,
                              y: artworkFrame.minY + artworkFrame.height * 0.39)

        for ribbon in ribbons {
            let p = ribbon.control.map {
                CGPoint(x: artworkFrame.minX + $0.0 * artworkFrame.width,
                        y: artworkFrame.maxY - $0.1 * artworkFrame.height)
            }
            let path = CGMutablePath()
            path.move(to: p[0])
            path.addCurve(to: p[3], control1: p[1], control2: p[2])
            ribbon.glow.path = path
            ribbon.core.path = path
        }
    }

    func update(_ time: Double, reduceMotion: Bool) {
        layer.isHidden = reduceMotion || time >= 3.85
        guard !layer.isHidden else { return }

        let ribbonFade = 1 - ThemeTiming.ease((time - 2.75) / 0.70)
        for ribbon in ribbons {
            let raw = (time - ribbon.start) / ribbon.duration
            let head = ThemeTiming.ease(raw)
            let tail = min(head, ThemeTiming.ease((raw - 0.34) / 0.82))
            ribbon.glow.strokeStart = tail
            ribbon.glow.strokeEnd = head
            ribbon.glow.opacity = Float(ribbonFade * 0.76)

            let tipTail = min(head, max(tail, head - 0.14))
            ribbon.core.strokeStart = tipTail
            ribbon.core.strokeEnd = head
            ribbon.core.opacity = Float(ribbonFade)
        }

        // Soft luminous bloom peaking in sync with the main note
        let pulse = exp(-pow((time - ThemeTiming.flashPeak) / 0.21, 2))
        let span = min(size.width, size.height) * (0.34 + pulse * 0.23)
        bloom.frame = CGRect(x: focusCenter.x - span / 2, y: focusCenter.y - span / 2,
                             width: span, height: span)
        bloom.opacity = Float(pulse * 0.28)

        // Subtle horizontal anamorphic light streak at the flash peak
        let streakPulse = exp(-pow((time - ThemeTiming.flashPeak) / 0.14, 2))
        let streakW = size.width * (0.48 + streakPulse * 0.42)
        let streakH = 11 + CGFloat(streakPulse) * 16
        flareStreak.frame = CGRect(x: focusCenter.x - streakW / 2, y: focusCenter.y - streakH / 2,
                                   width: streakW, height: streakH)
        flareStreak.opacity = Float(streakPulse * 0.78)

        // Multi-hue drifting starlight motes around Chino during the outline phase
        let moteEnvelope = ThemeTiming.ease((time - 0.18) / 1.0)
            * (1 - ThemeTiming.ease((time - 2.80) / 0.75))
        for (i, spark) in sparks.enumerated() {
            let angle = Double(i) * 2.39996 + time * 0.14
            let rx = size.width * (0.08 + Double((i * 5) % 17) / 68.0)
            let ry = size.height * (0.12 + Double((i * 7) % 19) / 52.0)
            let x = focusCenter.x + CGFloat(cos(angle)) * rx
            let y = focusCenter.y + CGFloat(sin(angle)) * ry + CGFloat(time) * 6
            let diameter: CGFloat = i.isMultiple(of: 4) ? 3.2 : (i.isMultiple(of: 2) ? 2.2 : 1.5)
            spark.frame = CGRect(x: x, y: y, width: diameter, height: diameter)
            spark.cornerRadius = diameter / 2
            let twinkle = 0.42 + 0.58 * pow(max(0, sin(time * 3.3 + Double(i) * 1.3)), 2)
            spark.opacity = Float(moteEnvelope * twinkle * 0.88)
        }
    }
}
