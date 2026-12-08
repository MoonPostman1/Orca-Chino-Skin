import AppKit
import CoreText
import ImageIO
import QuartzCore

private func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
    NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha).cgColor
}

struct Artwork {
    let open: CGImage
    let blink: CGImage
    let outline: CGImage

    init?(folder: URL) {
        func load(_ name: String) -> CGImage? {
            let url = folder.appendingPathComponent(name) as CFURL
            guard let source = CGImageSourceCreateWithURL(url, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        guard let open = load("chino-cafe.png"), let blink = load("chino-blink.png"),
              let outline = load("chino-outline.png"),
              open.width == blink.width, open.height == blink.height,
              open.width == outline.width, open.height == outline.height else { return nil }
        self.open = open
        self.blink = blink
        self.outline = outline
    }
}

enum ThemeTiming {
    static let boot: TimeInterval = 7.60
    static let fade: TimeInterval = 0.75
    static let skipFade: TimeInterval = 0.30
    static let flashPeak: TimeInterval = 3.00

    static func ease(_ fraction: Double) -> Double {
        let value = max(0, min(1, fraction))
        return value * value * (3 - 2 * value)
    }

    static func blink(at time: Double) -> Float {
        // One quick blink and a quieter return several seconds later.
        let phase = time.truncatingRemainder(dividingBy: 10.8)
        let distance = min(abs(phase - 1.22), abs(phase - 6.85))
        return Float(1 - ease((distance - 0.035) / 0.065))
    }
}

// Core Animation requires increasing stops inside the unit interval.
private func softEdgeStops(_ edge: Double, feather: Double) -> [NSNumber] {
    let lower = min(0.999, max(0, edge - feather))
    let upper = min(1, max(lower + 0.001, edge + feather))
    return [NSNumber(value: lower), NSNumber(value: upper)]
}

private func transparencyMask(_ coverage: (Double, Double) -> Double) -> CGImage? {
    let size = 192
    var pixels = [UInt8](repeating: 0, count: size * size * 4)
    for y in 0..<size {
        for x in 0..<size {
            let u = Double(x) / Double(size - 1)
            let v = Double(y) / Double(size - 1)
            let alpha = UInt8((255 * coverage(u, v)).rounded())
            let offset = (y * size + x) * 4
            pixels[offset] = alpha
            pixels[offset + 1] = alpha
            pixels[offset + 2] = alpha
            pixels[offset + 3] = alpha
        }
    }

    guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
    return CGImage(width: size, height: size, bitsPerComponent: 8,
                   bitsPerPixel: 32, bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
}

private final class EyeReveal {
    let layer = CALayer()
    private let closedImage = CALayer()
    private let eyeMask = CALayer()
    private let lift = CAGradientLayer()
    private let glint = CALayer()
    private let lidAngle = Double.pi * 17 / 180
    private let crop: CGRect
    private let imageSize: CGSize
    private let center: CGPoint

    init?(image: CGImage, center: CGPoint) {
        self.center = center
        imageSize = CGSize(width: image.width, height: image.height)
        let width = imageSize.width * 144 / 1672
        let height = imageSize.height * 128 / 941
        crop = CGRect(x: center.x * imageSize.width - width / 2,
                      y: center.y * imageSize.height - height / 2, width: width, height: height).integral
        guard let detail = image.cropping(to: crop) else { return nil }

        // Bitmap and crop coordinates run downward. The layer lift runs upward
        // perpendicular to the eyes' 17-degree slant.
        let cosine = cos(lidAngle)
        let sine = sin(lidAngle)
        let longRadius = imageSize.width * 69 / 1672
        let shortRadius = imageSize.height * 55.5 / 941
        let localCenterX = center.x * imageSize.width - crop.minX
        let localCenterY = center.y * imageSize.height - crop.minY
        let localCrop = crop
        eyeMask.contents = transparencyMask { u, v in
            let x = u * localCrop.width - localCenterX
            let y = localCenterY - v * localCrop.height
            let across = (x * cosine + y * sine) / longRadius
            let vertical = (-x * sine + y * cosine) / shortRadius
            return 1 - ThemeTiming.ease((hypot(across, vertical) - 0.79) / 0.19)
        }
        let shift = tan(lidAngle) * crop.height / (2 * crop.width)
        lift.startPoint = CGPoint(x: 0.5 + shift, y: 0)
        lift.endPoint = CGPoint(x: 0.5 - shift, y: 1)
        lift.colors = [CGColor(gray: 0, alpha: 0), CGColor(gray: 1, alpha: 1)]
        closedImage.contents = detail
        closedImage.mask = lift
        layer.mask = eyeMask
        layer.addSublayer(closedImage)
        glint.backgroundColor = color(0.85, 0.94, 1)
        glint.shadowColor = color(0.70, 0.86, 1)
        glint.shadowOffset = .zero
        glint.shadowOpacity = 0.7
        glint.shadowRadius = 2
        layer.addSublayer(glint)
    }

    func update(in artwork: CGRect, opened: Double, sparkle: Double) {
        let scaleX = artwork.width / imageSize.width
        let scaleY = artwork.height / imageSize.height
        let frame = CGRect(x: artwork.minX + crop.minX * scaleX,
                           y: artwork.maxY - crop.maxY * scaleY,
                           width: crop.width * scaleX, height: crop.height * scaleY)
        if layer.frame != frame {
            layer.frame = frame
            eyeMask.frame = layer.bounds
            closedImage.frame = layer.bounds
            lift.frame = layer.bounds
            let diameter = max(1, 4.3 * scaleX)
            let x = (center.x * imageSize.width - crop.minX + 6) * scaleX
            let y = (crop.maxY - center.y * imageSize.height + 8) * scaleY
            glint.frame = CGRect(x: x - diameter / 2, y: y - diameter / 2,
                                 width: diameter, height: diameter)
            glint.cornerRadius = diameter / 2
        }

        closedImage.isHidden = opened >= 1
        // Fully closed at zero. Then move a narrow soft edge up through the patch.
        if opened == 0 {
            closedImage.mask = nil
        } else if opened < 1 {
            if closedImage.mask == nil { closedImage.mask = lift }
            let edge = -0.08 + 1.16 * opened
            lift.locations = softEdgeStops(edge, feather: 0.026)
        }
        glint.opacity = Float(sparkle * 0.48)
        layer.isHidden = opened >= 1 && sparkle == 0
    }
}

private final class IntroOutline {
    let layer = CALayer()
    private let base = CALayer()
    private let colorSweep = CAGradientLayer()
    private let outlineMask = CALayer()
    private let reveal = CAGradientLayer()

    init(image: CGImage) {
        base.contents = image
        base.opacity = 0.84
        layer.addSublayer(base)
        outlineMask.contents = image
        colorSweep.mask = outlineMask
        colorSweep.colors = [
            color(0.29, 0.83, 1, 0), color(0.36, 0.86, 1, 0.92),
            color(0.69, 0.62, 1, 0.86), color(1, 0.65, 0.87, 0.88),
            color(1, 0.84, 0.57, 0.94), color(1, 0.86, 0.65, 0)
        ]
        colorSweep.locations = [0, 0.27, 0.44, 0.57, 0.77, 1]
        layer.addSublayer(colorSweep)
        reveal.startPoint = CGPoint(x: 0.5, y: 1)
        reveal.endPoint = CGPoint(x: 0.5, y: 0)
        reveal.colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 0, alpha: 0)]
        layer.mask = reveal
        layer.isHidden = true
    }

    func update(in frame: CGRect, elapsed: Double, reduceMotion: Bool) {
        if layer.frame != frame {
            layer.frame = frame
            [base, colorSweep, outlineMask, reveal].forEach { $0.frame = layer.bounds }
        }
        layer.isHidden = reduceMotion || elapsed <= 0.22 || elapsed >= 3.58
        guard !layer.isHidden else {
            layer.opacity = 0
            return
        }

        if elapsed < 2.65 {
            if layer.mask == nil { layer.mask = reveal }
            let progress = ThemeTiming.ease((elapsed - 0.22) / 2.43)
            let edge = -0.075 + 1.15 * progress
            reveal.locations = softEdgeStops(edge, feather: 0.075)
        } else {
            layer.mask = nil
        }
        let sweep = ThemeTiming.ease((elapsed - 0.22) / 2.88)
        let x = 0.25 + sweep * 0.77
        colorSweep.startPoint = CGPoint(x: x - 0.38, y: 0.86)
        colorSweep.endPoint = CGPoint(x: x + 0.38, y: 0.22)
        let flash = exp(-pow((elapsed - ThemeTiming.flashPeak) / 0.105, 2))
        base.opacity = Float(0.84 + 0.16 * flash)
        colorSweep.opacity = Float(0.69 + 0.31 * flash)
        layer.opacity = Float(1 - ThemeTiming.ease((elapsed - 3.05) / 0.53))
    }
}

private final class SceneText: CALayer {
    var line: CTLine?
    var centered = false

    override func draw(in context: CGContext) {
        guard let line else { return }
        var descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, nil, &descent, nil)
        context.textMatrix = .identity
        let x = centered ? (bounds.width - width) / 2 : 0
        context.textPosition = CGPoint(x: x, y: ceil(descent))
        CTLineDraw(line, context)
    }
}

final class ThemeScene {
    enum Layout {
        case startup
        case background
    }

    enum SkipState {
        case idle, hovered, pressed
    }

    let root = CALayer()
    private let layout: Layout
    private let feather = CALayer()
    private let art = CALayer()
    private let eyes: [EyeReveal]
    private let introOutline: IntroOutline?
    private let portrait = CALayer()
    private let introShade = CAGradientLayer()
    private let introEffects: IntroEffects?
    private let snow = CALayer()
    private let steam = CALayer()
    private let boot = CALayer()
    private let poster = CALayer()
    private let posterShade = CAGradientLayer()
    private let posterRule = CAGradientLayer()

    private let brand = SceneText()
    private let title = SceneText()
    private let subtitle = SceneText()
    private let subtitleContinuation = SceneText()
    private let skip = SceneText()
    private let caption = SceneText()
    private let progressLabel = SceneText()
    private let progressTrack = CALayer()
    private let progressFill = CALayer()
    private let skipPill = CALayer()
    private let videoSurface = CALayer()
    private var videoLayer: CALayer?
    private let flakes: [CALayer]
    private let wisps: [CAGradientLayer]

    private var size = CGSize.zero
    private var imageRect = CGRect.zero
    private var imageSize: CGSize

    init(artwork: Artwork, scale: CGFloat, layout: Layout = .startup) {
        self.layout = layout
        introEffects = layout == .startup ? IntroEffects() : nil
        introOutline = layout == .startup ? IntroOutline(image: artwork.outline) : nil
        eyes = [CGPoint(x: 0.6985, y: 0.3875), CGPoint(x: 0.8102, y: 0.3520)].compactMap {
            EyeReveal(image: artwork.blink, center: $0)
        }
        imageSize = CGSize(width: artwork.open.width, height: artwork.open.height)
        root.masksToBounds = true
        if layout == .startup {
            root.backgroundColor = NSColor(srgbRed: 0.013, green: 0.024, blue: 0.054, alpha: 1).cgColor
            root.cornerRadius = 12
            introShade.startPoint = CGPoint(x: 0.5, y: 0)
            introShade.endPoint = CGPoint(x: 0.5, y: 1)
            introShade.colors = [
                color(0.012, 0.023, 0.049, 0.80),
                color(0.012, 0.023, 0.049, 0),
                color(0.012, 0.023, 0.049, 0),
                color(0.012, 0.023, 0.049, 0.31)
            ]
            introShade.locations = [0, 0.17, 0.91, 1]
        } else {
            feather.contents = Self.featherMask()
            root.mask = feather
        }
        root.contentsScale = scale
        art.contents = artwork.open

        flakes = (0..<24).map { index in
            let flake = CALayer()
            flake.backgroundColor = color(0.78, 0.9, 1)
            flake.shadowColor = color(0.55, 0.76, 1)
            flake.shadowOpacity = 0.75
            flake.shadowRadius = 3
            flake.shadowOffset = .zero
            flake.opacity = index.isMultiple(of: 4) ? 0.56 : 0.34
            return flake
        }
        wisps = (0..<3).map { _ in
            let wisp = CAGradientLayer()
            wisp.type = .radial
            wisp.startPoint = CGPoint(x: 0.5, y: 0.5)
            wisp.endPoint = CGPoint(x: 1, y: 1)
            wisp.colors = [color(0.79, 0.86, 1, 0.6), color(0.72, 0.79, 1, 0)]
            return wisp
        }

        portrait.addSublayer(art)
        eyes.forEach { portrait.addSublayer($0.layer) }
        root.addSublayer(portrait)
        if let introOutline { root.addSublayer(introOutline.layer) }
        [snow, steam, videoSurface].forEach(root.addSublayer)
        videoSurface.masksToBounds = true
        if let introEffects {
            root.addSublayer(introShade)
            root.addSublayer(introEffects.layer)
            root.addSublayer(boot)
        }
        flakes.forEach(snow.addSublayer)
        wisps.forEach(steam.addSublayer)
        [poster, progressTrack, skipPill].forEach(boot.addSublayer)
        posterShade.startPoint = CGPoint(x: 0, y: 0.5)
        posterShade.endPoint = CGPoint(x: 1, y: 0.5)
        posterShade.colors = [color(0.014, 0.027, 0.057, 0.65), color(0.014, 0.027, 0.057, 0.37),
                              color(0.014, 0.027, 0.057, 0)]
        posterShade.locations = [0, 0.20, 0.43]
        poster.addSublayer(posterShade)
        posterRule.startPoint = CGPoint(x: 0, y: 0.5)
        posterRule.endPoint = CGPoint(x: 1, y: 0.5)
        posterRule.colors = [color(0.62, 0.86, 1, 0.90), color(0.53, 0.75, 1, 0.52),
                             color(0.42, 0.63, 0.97, 0)]
        posterRule.locations = [0, 0.60, 1]
        poster.addSublayer(posterRule)
        progressTrack.backgroundColor = color(0.80, 0.88, 1, 0.25)
        progressTrack.cornerRadius = 1
        progressTrack.addSublayer(progressFill)
        progressFill.backgroundColor = color(0.62, 0.82, 1, 0.98)
        progressFill.cornerRadius = 1
        setSkipControl(.idle, animated: false)
        skipPill.borderWidth = 1
        skipPill.cornerRadius = 16
        [brand, title, subtitle, subtitleContinuation, caption].forEach {
            poster.addSublayer($0)
            $0.contentsScale = scale
            $0.shadowColor = color(0.018, 0.034, 0.07)
            $0.shadowOpacity = 0.44
            $0.shadowRadius = 3.5
            $0.shadowOffset = CGSize(width: 0, height: -1)
        }
        [progressLabel, skip].forEach {
            boot.addSublayer($0)
            $0.contentsScale = scale
            $0.centered = true
        }
    }

    var skipControlFrame: CGRect { skipPill.frame }

    func setSkipControl(_ state: SkipState, animated: Bool = true) {
        let background: CGColor
        let border: CGColor
        switch state {
        case .idle:
            background = color(0.045, 0.065, 0.12, 0.78)
            border = color(0.77, 0.87, 1, 0.37)
        case .hovered:
            background = color(0.085, 0.126, 0.21, 0.86)
            border = color(0.80, 0.90, 1, 0.62)
        case .pressed:
            background = color(0.12, 0.18, 0.28, 0.91)
            border = color(0.88, 0.95, 1, 0.86)
        }

        let previous = skipPill.presentation() ?? skipPill
        let oldBackground = previous.backgroundColor
        let oldBorder = previous.borderColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        skipPill.backgroundColor = background
        skipPill.borderColor = border
        CATransaction.commit()

        for (key, from, to) in [("backgroundColor", oldBackground, background), ("borderColor", oldBorder, border)] {
            if animated, let from {
                let fade = CABasicAnimation(keyPath: key)
                fade.fromValue = from
                fade.toValue = to
                fade.duration = state == .pressed ? 0.07 : 0.13
                fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                skipPill.add(fade, forKey: key)
            } else {
                skipPill.removeAnimation(forKey: key)
            }
        }
    }

    private static func featherMask() -> CGImage? {
        transparencyMask { u, v in
            let distance = hypot((u - 0.59) / 0.43, (v - 0.42) / 0.50)
            let portrait = 1 - ThemeTiming.ease((distance - 0.36) / 0.63)
            let edge = ThemeTiming.ease(min(u, 1 - u, v, 1 - v) / 0.13)
            let chatSide = ThemeTiming.ease((u - 0.18) / 0.28)
            return portrait * edge * chatSide
        }
    }

    func resize(_ newSize: CGSize) {
        guard size != newSize else { return }
        size = newSize
        let full = CGRect(origin: .zero, size: size)
        root.frame = full
        [portrait, snow, steam, boot, videoSurface].forEach { $0.frame = full }
        videoLayer?.frame = full

        // Keep Chino's face in view for both widescreen and tall Orca windows.
        let fit = max(size.width / imageSize.width, size.height / imageSize.height) * 1.025
        let width = imageSize.width * fit
        let height = imageSize.height * fit
        if layout == .background {
            feather.frame = full
            imageRect = CGRect(x: size.width * 0.57 - width * 0.77,
                               y: size.height * 0.61 - height * 0.61,
                               width: width, height: height)
            return
        }
        // Preserve the 16:9 artwork at its native aspect. For a taller window,
        // keep the right edge in view and crop from the quieter left side.
        let introFit = max(size.width / imageSize.width, size.height / imageSize.height)
        let introWidth = imageSize.width * introFit
        let introHeight = imageSize.height * introFit
        // Keep a left column for the copy in especially narrow windows.
        let leftOfFace = size.width * 0.445 - introWidth * 0.65
        imageRect = CGRect(x: max(size.width - introWidth, leftOfFace), y: size.height - introHeight,
                           width: introWidth, height: introHeight)
        introShade.frame = full
        poster.frame = full
        posterShade.frame = full
        posterShade.opacity = Float(1 - ThemeTiming.ease((size.width / size.height - 0.78) / 0.25))
        introEffects?.resize(size, artworkFrame: imageRect)
        let margin = min(72, max(24, size.width * 0.057))
        let hairClearance = imageRect.minX + introWidth * 0.58 - 14
        let posterRight = min(size.width * 0.42, max(margin + 112, hairClearance))
        let posterWidth = posterRight - margin
        let wrapsGreeting = posterWidth < 246
        let posterBaseline = max(100, size.height * 0.28)
        let titleSize = min(46, max(34, size.width * 0.036))
        setText(brand, "RABBIT HOUSE", font: .monospacedSystemFont(ofSize: 10, weight: .medium),
                color: color(0.70, 0.83, 0.99), tracking: 3.8,
                frame: CGRect(x: margin, y: posterBaseline + titleSize + 15, width: posterWidth, height: 16))
        setText(title, "Orca", font: NSFont(name: "Baskerville", size: titleSize) ?? .systemFont(ofSize: titleSize),
                color: color(0.94, 0.97, 1), tracking: -0.75,
                frame: CGRect(x: margin - 1, y: posterBaseline + 9, width: posterWidth, height: titleSize + 4))
        posterRule.frame = CGRect(x: margin, y: posterBaseline - 5,
                                 width: min(82, posterWidth * 0.44), height: 1)
        let greetingFont = NSFont.systemFont(ofSize: 14, weight: .medium)
        let greetingColor = color(0.95, 0.97, 1)
        let greetingY = posterBaseline - 34
        let firstLine = wrapsGreeting ? "お店のお手伝い、" : "お店のお手伝い、ありがとうございます。"
        setText(subtitle, firstLine, font: greetingFont, color: greetingColor, tracking: 0.45,
                frame: CGRect(x: margin, y: greetingY, width: posterWidth, height: 21), fitWidth: true)
        subtitleContinuation.isHidden = !wrapsGreeting
        if wrapsGreeting {
            setText(subtitleContinuation, "ありがとうございます。", font: greetingFont, color: greetingColor, tracking: 0.45,
                    frame: CGRect(x: margin, y: greetingY - 19, width: posterWidth, height: 21), fitWidth: true)
        }
        setText(caption, "谢谢你来店里帮忙。", font: .systemFont(ofSize: 12, weight: .medium),
                color: color(0.76, 0.84, 0.97), tracking: 0.8,
                frame: CGRect(x: margin, y: posterBaseline - (wrapsGreeting ? 73 : 56), width: posterWidth, height: 18),
                fitWidth: true)
        let trackWidth = min(320, size.width * 0.36)
        let trackX = (size.width - trackWidth) / 2
        progressTrack.frame = CGRect(x: trackX, y: 21, width: trackWidth, height: 2)
        setText(progressLabel, "正在进入…", font: .systemFont(ofSize: 11, weight: .medium),
                color: color(0.82, 0.90, 1), tracking: 1.05,
                frame: CGRect(x: trackX, y: 34, width: trackWidth, height: 16))
        let pillWidth: CGFloat = 143
        skipPill.frame = CGRect(x: size.width - min(28, margin) - pillWidth, y: 12, width: pillWidth, height: 32)
        setText(skip, "▸ 点击画面跳过", font: .systemFont(ofSize: 12, weight: .semibold),
                color: color(0.91, 0.95, 1), tracking: 0.5,
                frame: skipPill.frame.insetBy(dx: 0, dy: 8))
    }

    func setVideoLayer(_ layer: CALayer?) {
        guard videoLayer !== layer else { return }
        videoLayer?.removeFromSuperlayer()
        videoLayer = layer
        if let layer {
            layer.frame = videoSurface.bounds
            videoSurface.addSublayer(layer)
        }
    }

    private func setText(_ layer: SceneText, _ value: String, font: NSFont, color: CGColor,
                         tracking: CGFloat, frame: CGRect, fitWidth: Bool = false) {
        func line(font: NSFont, tracking: CGFloat) -> CTLine {
            let attributed = NSAttributedString(string: value, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                NSAttributedString.Key(kCTKernAttributeName as String): tracking
            ])
            return CTLineCreateWithAttributedString(attributed)
        }
        let measured = line(font: font, tracking: tracking)
        let textWidth = CTLineGetTypographicBounds(measured, nil, nil, nil)
        if fitWidth, textWidth > frame.width, frame.width > 0 {
            let scale = frame.width / textWidth
            let fittedFont = NSFont(descriptor: font.fontDescriptor, size: font.pointSize * scale) ?? font
            layer.line = line(font: fittedFont, tracking: tracking * scale)
        } else {
            layer.line = measured
        }
        layer.frame = frame
        layer.setNeedsDisplay()
    }

    func update(time: TimeInterval, startup: Double?, reduceMotion: Bool,
                duration: Double = ThemeTiming.boot) {
        let hasVideo = videoLayer != nil
        if layout == .startup {
            let progress = max(0, min(1, (startup ?? ThemeTiming.boot) / duration))
            progressFill.frame = CGRect(x: 0, y: 0, width: progressTrack.bounds.width * progress,
                                        height: progressTrack.bounds.height)
            introShade.opacity = hasVideo ? 0.42 : 1
        }
        portrait.isHidden = hasVideo
        poster.isHidden = hasVideo
        snow.isHidden = hasVideo || reduceMotion
        steam.isHidden = hasVideo || reduceMotion
        if hasVideo {
            introOutline?.update(in: imageRect, elapsed: 0, reduceMotion: true)
            introEffects?.update(0, reduceMotion: true)
            return
        }
        let elapsed = startup ?? ThemeTiming.boot
        let frame: CGRect
        if layout == .startup {
            let zoom = reduceMotion ? 0 : 0.016 * ThemeTiming.ease((elapsed - 3.60) / 4.00)
            let width = imageRect.width * (1 + zoom)
            let height = imageRect.height * (1 + zoom)
            frame = CGRect(x: imageRect.maxX - width, y: imageRect.maxY - height,
                           width: width, height: height)
        } else {
            let drift = reduceMotion ? 0 : sin(time * 0.36)
            frame = imageRect.offsetBy(dx: drift * size.width * 0.005,
                                       dy: drift * size.height * 0.003)
        }
        art.frame = frame
        if !reduceMotion {
            updateWeather(at: time, imageFrame: frame)
        }

        guard layout == .startup else {
            let opened = reduceMotion ? 1 : 1 - Double(ThemeTiming.blink(at: time))
            eyes.forEach { $0.update(in: frame, opened: opened, sparkle: 0) }
            return
        }

        let reveal = ThemeTiming.ease((elapsed - 2.85) / 0.83)
        let eyeStart = 4.30
        let eyeDuration = 0.34
        let eyeProgress = max(0, min(1, (elapsed - eyeStart) / eyeDuration))
        let openingEyes = reduceMotion ? 1 : 1 - pow(1 - eyeProgress, 2.4)
        let sparkle = reduceMotion ? 0 : ThemeTiming.ease((elapsed - 4.60) / 0.12)
            * (1 - ThemeTiming.ease((elapsed - 4.72) / 0.33))
        portrait.opacity = Float(reveal)
        eyes.forEach { $0.update(in: frame, opened: openingEyes, sparkle: sparkle) }
        introOutline?.update(in: frame, elapsed: elapsed, reduceMotion: reduceMotion)
        snow.opacity = Float(reveal * 0.74)
        steam.opacity = Float(reveal)
        introEffects?.update(elapsed, reduceMotion: reduceMotion)

        let captionOpacity = ThemeTiming.ease((elapsed - 4.68) / 0.40)
            * (1 - ThemeTiming.ease((elapsed - 6.55) / 0.55))
        subtitle.opacity = Float(captionOpacity)
        subtitleContinuation.opacity = subtitle.opacity
        caption.opacity = subtitle.opacity
        [brand, title, posterRule].forEach { $0.opacity = Float(0.44 + reveal * 0.56) }
    }

    private func updateWeather(at time: TimeInterval, imageFrame frame: CGRect) {
        for (index, flake) in flakes.enumerated() {
            let phase = (time * (0.082 + Double(index % 4) * 0.03) + Double(index) * 0.618)
                .truncatingRemainder(dividingBy: 1)
            let column = Double((index * 17) % 23) / 23
            let x = 0.421 + column * 0.16 + 0.008 * sin(phase * 7 + Double(index))
            let y = 0.98 - phase * 0.64
            let diameter = CGFloat(1 + index % 3) * min(1.45, size.width / 780)
            flake.frame = CGRect(x: frame.minX + x * frame.width, y: frame.minY + y * frame.height,
                                 width: diameter, height: diameter)
            flake.cornerRadius = diameter / 2
            let edgeFade = min(1, phase * 12, (1 - phase) * 12)
            flake.opacity = Float((index.isMultiple(of: 4) ? 0.56 : 0.34) * edgeFade)
        }
        for (index, wisp) in wisps.enumerated() {
            let phase = (time * 0.6 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let x = 0.771 + 0.012 * phase + 0.003 * sin(phase * 7 + Double(index))
            let y = 0.422 + phase * 0.085
            let width = frame.width * (0.008 + phase * 0.018)
            let height = frame.height * (0.022 + phase * 0.05)
            wisp.frame = CGRect(x: frame.minX + x * frame.width - width / 2,
                                y: frame.minY + y * frame.height, width: width, height: height)
            wisp.opacity = Float(0.54 * sin(.pi * phase))
        }
    }
}
