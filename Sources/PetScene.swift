import AppKit
import AVFoundation
import CoreText
import ImageIO
import QuartzCore
import UniformTypeIdentifiers

struct PetLine: Equatable {
    let resource: String
    let japanese: String
    let chinese: String

    static let all = [
        PetLine(resource: "chino-cafe-thanks", japanese: "お店のお手伝い、ありがとうございます。", chinese: "谢谢你来店里帮忙。"),
        PetLine(resource: "chino-cafe-happy", japanese: "賑やかになって、私も楽しいです。", chinese: "店里变得热闹了，我也很开心。"),
        PetLine(resource: "chino-room-enter", japanese: "ちょっとお部屋にお邪魔してもいいですか？", chinese: "请问我可以进去打扰一下吗？"),
        PetLine(resource: "chino-peaceful", japanese: "それに、何だか安心します。", chinese: "而且，总觉得很安心。"),
        PetLine(resource: "chino-tired-rest", japanese: "はー、今日も疲れました。", chinese: "啊——今天也好累。"),
        PetLine(resource: "chino-thank-you", japanese: "ありがとうございます。", chinese: "非常感谢。"),
        PetLine(resource: "chino-excuse-me", japanese: "では、失礼します。", chinese: "那么，打扰了。"),
        PetLine(resource: "chino-father-tippy", japanese: "父もティッピーも仕事で…", chinese: "爸爸和提比都在忙工作…"),
        PetLine(resource: "chino-no-trouble", japanese: "迷惑でなければよかったです。", chinese: "没有给你添麻烦真是太好了。"),
        PetLine(resource: "chino-today-pajama", japanese: "「今日のパジャマ」ですか？", chinese: "是在说「今天的睡衣」吗？"),
        PetLine(resource: "chino-blue-pajama", japanese: "今日は水色のパジャマにしてみました。", chinese: "今天试着换上了水色的睡衣。"),
        PetLine(resource: "chino-how-is-it", japanese: "どうですか？", chinese: "觉得怎么样呢？"),
        PetLine(resource: "chino-cute-like-me", japanese: "「私らしくって、かわいい」ですか？", chinese: "「很像我的风格、很可爱」是吗？"),
        PetLine(resource: "chino-not-a-kid", japanese: "子供扱いはやめてください。", chinese: "请不要把我当成小孩子对待。"),
        PetLine(resource: "chino-late-hour", japanese: "もうこんな時間ですし…", chinese: "都已经到这个时间了呢…"),
        PetLine(resource: "chino-if-you-like", japanese: "もしよかったらでいいのですが…", chinese: "如果可以的话就好了…"),
        PetLine(resource: "chino-stay-together", japanese: "何だか一緒にいたい気分でして。", chinese: "总觉得现在很想待在一起呢。"),
        PetLine(resource: "chino-too-close-shy", japanese: "こんなに近くだと、照れますね。", chinese: "离得这么近的话，会害羞的呢。"),
        PetLine(resource: "chino-calming-scent", japanese: "何だか落ち着く匂いもします。", chinese: "总觉得能闻到让人安心的味道。"),
        PetLine(resource: "chino-wheat-scent", japanese: "小麦の匂いでしょうか？", chinese: "是小麦粉的香气吗？"),
        PetLine(resource: "chino-fluffy-too", japanese: "私もふわふわですか？", chinese: "我也是软乎乎的吗？"),
        PetLine(resource: "chino-stop-embarrassed", japanese: "や、やめてください、恥ずかしい…", chinese: "请、请停下来，好害羞啊…"),
        PetLine(resource: "chino-didnt-say-yes", japanese: "いいって言ってないじゃないですか！", chinese: "我不是还没说同意吗！"),
        PetLine(resource: "chino-hold-hands", japanese: "手なら繋いであげてもいいですよ。", chinese: "只是牵手的话，倒是可以哦。"),
        PetLine(resource: "chino-cant-sleep", japanese: "眠れないのですか？", chinese: "睡不着吗？")
    ]
}

struct PetArtwork {
    static let width = 366
    static let height = 640
    let open: CGImage
    let blink: CGImage
    private let alpha: [UInt8]

    init?(folder: URL) {
        func image(named name: String) -> CGImage? {
            let url = folder.appendingPathComponent(name + ".png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  image.width == Self.width, image.height == Self.height else { return nil }
            return image
        }
        guard let open = image(named: "chino-pet-open"), let blink = image(named: "chino-pet-blink"),
              let pixels = CGContext(data: nil, width: Self.width, height: Self.height, bitsPerComponent: 8,
                                     bytesPerRow: Self.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                         CGBitmapInfo.byteOrder32Big.rawValue), let data = pixels.data else { return nil }
        pixels.draw(open, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        alpha = (0..<(Self.width * Self.height)).map { bytes[$0 * 4 + 3] }
        guard alpha.contains(0), alpha.contains(255) else { return nil }
        self.open = open
        self.blink = blink
    }

    func containsInk(at point: CGPoint, in frame: CGRect) -> Bool {
        guard frame.contains(point) else { return false }
        let x = min(Self.width - 1, Int((point.x - frame.minX) / frame.width * CGFloat(Self.width)))
        let y = min(Self.height - 1, Int((frame.maxY - point.y) / frame.height * CGFloat(Self.height)))
        return alpha[y * Self.width + x] >= 92
    }
}

struct PetPlacement: Equatable {
    let panel: CGRect
    let character: CGRect
    let bubbleWidth: CGFloat
    let bubbleOnLeft: Bool
    let offset: CGPoint
    private let visible: CGRect
    private let windowHeight: CGFloat

    init?(visible: CGRect, windowHeight: CGFloat, offset: CGPoint? = nil) {
        self.visible = visible
        self.windowHeight = windowHeight
        let height = min(215, max(155, (windowHeight * 0.22).rounded()))
        let width = height * CGFloat(PetArtwork.width) / CGFloat(PetArtwork.height)
        let leftPadding: CGFloat = 8
        let footPadding: CGFloat = 9
        let rightPadding: CGFloat = 8
        let topPadding: CGFloat = 28
        let gap: CGFloat = 5
        let defaultRightInset = max(64, (visible.width * 0.052).rounded())
        let defaultBottomInset = max(96, (visible.height * 0.11).rounded())
        let minX = ceil(visible.minX + leftPadding)
        let maxX = floor(visible.maxX - rightPadding - width)
        let minY = ceil(visible.minY + footPadding)
        let maxY = floor(visible.maxY - topPadding - height)
        guard maxX - minX >= 150, minY <= maxY else { return nil }

        let requestedX = visible.maxX - (offset?.x ?? defaultRightInset) - width
        let x = min(maxX, max(minX, offset == nil ? floor(requestedX) : requestedX.rounded()))
        let y = min(maxY, max(minY, (visible.minY + (offset?.y ?? defaultBottomInset)).rounded()))
        self.offset = CGPoint(x: visible.maxX - x - width, y: y - visible.minY)

        let leftSpace = x - minX - gap
        let rightSpace = visible.maxX - rightPadding - x - width - gap
        bubbleOnLeft = leftSpace >= 150 || leftSpace >= rightSpace
        bubbleWidth = min(246, max(150, floor(bubbleOnLeft ? leftSpace : rightSpace)))
        let panelLeft = max(ceil(visible.minX), x - leftPadding - (bubbleOnLeft ? bubbleWidth + gap : 0))
        let panelRight = min(floor(visible.maxX), ceil(x + width + rightPadding + (bubbleOnLeft ? 0 : bubbleWidth + gap)))
        panel = CGRect(x: panelLeft, y: y - footPadding, width: panelRight - panelLeft, height: footPadding + height + topPadding)
        character = CGRect(x: x - panelLeft, y: footPadding, width: width, height: height)
    }

    func repositioned(to offset: CGPoint) -> PetPlacement? {
        PetPlacement(visible: visible, windowHeight: windowHeight, offset: offset)
    }
}

@MainActor
final class PetScene {
    let root = CALayer()
    private let sprite = CALayer()
    private let open = CALayer()
    private let blink = CALayer()
    private let shadow = CAGradientLayer()
    private let steam: [CAShapeLayer]
    private let bubble = CALayer()
    private let scale: CGFloat
    private var placement: PetPlacement?
    private var greeting: (line: PetLine, started: TimeInterval)?
    private var avoidance = (started: TimeInterval.zero, from: 0.94, to: 0.94)
    var movingCharacter: CGRect { sprite.frame }
    static let greetingDuration: TimeInterval = 3.2

    init(artwork: PetArtwork, scale: CGFloat) {
        self.scale = scale
        steam = (0..<3).map { _ in
            let wisp = CAShapeLayer()
            let path = CGMutablePath()
            path.move(to: .zero)
            path.addCurve(to: CGPoint(x: 2.5, y: 12), control1: CGPoint(x: -4.2, y: 3.5),
                          control2: CGPoint(x: 5.5, y: 8))
            wisp.path = path
            wisp.bounds = CGRect(x: -7, y: 0, width: 14, height: 14)
            wisp.anchorPoint = CGPoint(x: 0.5, y: 0)
            wisp.fillColor = nil
            wisp.strokeColor = CGColor(red: 0.76, green: 0.82, blue: 0.91, alpha: 1)
            wisp.shadowColor = CGColor(red: 0.59, green: 0.68, blue: 0.82, alpha: 1)
            wisp.shadowOffset = .zero
            wisp.shadowOpacity = 0.55
            wisp.shadowRadius = 1.5
            wisp.lineCap = .round
            wisp.lineWidth = 1.15
            return wisp
        }
        shadow.type = .radial
        shadow.startPoint = CGPoint(x: 0.5, y: 0.5)
        shadow.endPoint = CGPoint(x: 1, y: 0.89)
        shadow.colors = [CGColor(red: 0.10, green: 0.16, blue: 0.26, alpha: 0.24),
                         CGColor(red: 0.10, green: 0.16, blue: 0.26, alpha: 0.08), CGColor(gray: 0, alpha: 0)]
        shadow.locations = [0, 0.52, 1]
        open.contents = artwork.open
        blink.contents = artwork.blink
        blink.opacity = 0
        sprite.addSublayer(open)
        sprite.addSublayer(blink)
        root.addSublayer(shadow)
        root.addSublayer(sprite)
        steam.forEach(root.addSublayer)
        bubble.contentsScale = scale
        bubble.isHidden = true
        root.addSublayer(bubble)
    }

    func place(_ newPlacement: PetPlacement) {
        guard newPlacement != placement else { return }
        let needsBubbleLayout = newPlacement.bubbleWidth != placement?.bubbleWidth || newPlacement.bubbleOnLeft != placement?.bubbleOnLeft
        placement = newPlacement
        root.frame = CGRect(origin: .zero, size: newPlacement.panel.size)
        let character = newPlacement.character
        shadow.frame = CGRect(x: character.minX + character.width * 0.15, y: character.minY - 4,
                              width: character.width * 0.72, height: 13)
        if needsBubbleLayout { layoutBubble() }
    }

    func greet(with line: PetLine, at time: TimeInterval) {
        greeting = (line, time)
        layoutBubble()
    }

    func reset() {
        greeting = nil
        bubble.isHidden = true
        avoidance = (0, 0.94, 0.94)
    }

    func update(at time: TimeInterval, avoiding: Bool, reduceMotion: Bool) {
        guard let placement else { return }
        func currentOpacity() -> Double {
            avoidance.from + (avoidance.to - avoidance.from) * ThemeTiming.ease((time - avoidance.started) / 0.18)
        }
        let target = avoiding ? 0.14 : 0.94
        if avoidance.to != target { avoidance = (time, currentOpacity(), target) }
        let opacity = currentOpacity()
        sprite.opacity = Float(opacity)
        shadow.opacity = Float(opacity / 0.94)

        let elapsed = greeting.map { time - $0.started } ?? Self.greetingDuration
        let bounce = reduceMotion ? 0 : max(0, 1 - elapsed / 0.52) * sin(elapsed * .pi * 2 / 0.45)
        let breathing = reduceMotion ? 0 : sin(time * .pi * 2 / 4.8) * 1.5
        let base = placement.character
        let width = base.width * (1 - bounce * 0.028)
        sprite.frame = CGRect(x: base.midX - width / 2, y: base.minY + breathing + bounce * 7,
                              width: width, height: base.height * (1 + 0.028 * bounce))
        open.frame = sprite.bounds
        blink.frame = sprite.bounds

        let phase = time.truncatingRemainder(dividingBy: 12.7)
        let distance = min(abs(phase - 2.2), abs(phase - 7.9))
        let naturalBlink = reduceMotion ? 0 : 1 - ThemeTiming.ease((distance - 0.022) / 0.075)
        let greetingBlink = ThemeTiming.ease(elapsed / 0.075) * (1 - ThemeTiming.ease((elapsed - 0.35) / 0.14))
        blink.opacity = Float(max(naturalBlink, greetingBlink))

        for (index, wisp) in steam.enumerated() {
            wisp.isHidden = reduceMotion
            if reduceMotion { continue }
            let life = (time / 2.25 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            // The cup in these sprites sits left of center. Follow the sprite's motion.
            let cup = CGPoint(x: sprite.frame.minX + sprite.frame.width * 0.32,
                              y: sprite.frame.minY + sprite.frame.height * 0.307)
            wisp.position = CGPoint(x: cup.x + Double(index - 1) * 3.2 + sin(life * .pi * 2 + Double(index)) * 2.6,
                                    y: cup.y + 2 + life * 15)
            wisp.opacity = Float(opacity * 0.57 * sin(life * .pi))
        }

        let departing = ThemeTiming.ease((elapsed - 2.82) / (Self.greetingDuration - 2.82))
        bubble.isHidden = greeting == nil || elapsed >= Self.greetingDuration
        bubble.opacity = Float(ThemeTiming.ease(elapsed / 0.16) * (1 - departing))
        let rise = reduceMotion ? 0 : (1 - ThemeTiming.ease(elapsed / 0.23)) * -5
        let size = bubble.bounds.size
        let bubbleX = placement.bubbleOnLeft ? base.minX + 3 - size.width / 2 : base.maxX - 3 + size.width / 2
        bubble.position = CGPoint(x: min(root.bounds.width - size.width / 2, max(size.width / 2, bubbleX)),
                                  y: base.maxY - 34 + rise)
    }

    private func layoutBubble() {
        guard let placement, let greeting,
              let graphic = Self.bubbleImage(for: greeting.line, availableWidth: placement.bubbleWidth,
                                            tailOnRight: placement.bubbleOnLeft, scale: scale) else { return }
        bubble.contents = graphic
        bubble.bounds = CGRect(x: 0, y: 0, width: CGFloat(graphic.width) / scale, height: CGFloat(graphic.height) / scale)
    }

    private static func bubbleImage(for line: PetLine, availableWidth: CGFloat, tailOnRight: Bool, scale: CGFloat) -> CGImage? {
        let bodyInset: CGFloat = 8
        let textInset: CGFloat = 13
        let horizontalPadding = bodyInset * 2 + textInset * 2 + 7
        func attributes(_ font: String, size: CGFloat, color: CGColor) -> [NSAttributedString.Key: Any] {
            [NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(font as CFString, size, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]
        }
        let japanese = attributes("HiraginoSans-W5", size: 13, color: CGColor(red: 0.96, green: 0.97, blue: 1, alpha: 1))
        let chinese = attributes("PingFangSC-Regular", size: 11, color: CGColor(red: 0.73, green: 0.80, blue: 0.92, alpha: 1))
        func widthOfLine(_ string: String, _ style: [NSAttributedString.Key: Any]) -> CGFloat {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: style))
            return ceil(CTLineGetTypographicBounds(line, nil, nil, nil)) + 1
        }
        var japaneseText = line.japanese
        if widthOfLine(japaneseText, japanese) > availableWidth - horizontalPadding,
           let split = japaneseText.range(of: "、") ?? japaneseText.range(of: "お部屋に") {
            japaneseText.insert("\n", at: split.upperBound)
        }
        let japaneseWidth = japaneseText.components(separatedBy: "\n").map { widthOfLine($0, japanese) }.max() ?? 0
        let width = min(availableWidth, max(144, max(japaneseWidth, widthOfLine(line.chinese, chinese)) + horizontalPadding))
        let textWidth = width - horizontalPadding
        func text(_ string: String, _ style: [NSAttributedString.Key: Any]) -> (CTFramesetter, CGFloat) {
            let setter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: string, attributes: style))
            let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                                                                    CGSize(width: textWidth, height: .greatestFiniteMagnitude), nil)
            return (setter, ceil(size.height) + 1)
        }
        let (ja, jaHeight) = text(japaneseText, japanese)
        let (zh, zhHeight) = text(line.chinese, chinese)
        let height = 41 + jaHeight + zhHeight
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: Int(ceil(width * scale)), height: Int(ceil(height * scale)),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: space, colors: [
                  CGColor(red: 0.13, green: 0.19, blue: 0.30, alpha: 0.98),
                  CGColor(red: 0.065, green: 0.10, blue: 0.18, alpha: 0.98)
              ] as CFArray, locations: [0, 1]) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let left = bodyInset
        let right = width - bodyInset - 7
        let bottom = bodyInset
        let top = height - bodyInset
        let radius: CGFloat = 12
        let outline = CGMutablePath()
        outline.move(to: CGPoint(x: left + radius, y: bottom))
        outline.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: top), radius: radius)
        outline.addLine(to: CGPoint(x: right, y: bottom + 14))
        outline.addQuadCurve(to: CGPoint(x: right + 7, y: bottom + 13), control: CGPoint(x: right + 3, y: bottom + 13))
        outline.addQuadCurve(to: CGPoint(x: right, y: bottom + 24), control: CGPoint(x: right + 2, y: bottom + 18))
        outline.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: left, y: top), radius: radius)
        outline.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: left, y: bottom), radius: radius)
        outline.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: right, y: bottom), radius: radius)
        outline.closeSubpath()
        ctx.saveGState()
        if !tailOnRight {
            ctx.translateBy(x: width, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 6, color: CGColor(gray: 0.05, alpha: 0.33))
        ctx.setFillColor(CGColor(gray: 0.12, alpha: 0.98))
        ctx.addPath(outline)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(outline)
        ctx.clip()
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom), options: [])
        ctx.restoreGState()
        ctx.addPath(outline)
        ctx.setStrokeColor(CGColor(red: 0.63, green: 0.76, blue: 0.97, alpha: 0.46))
        ctx.setLineWidth(0.8)
        ctx.strokePath()
        ctx.restoreGState()

        let x = left + textInset + (tailOnRight ? 0 : 7)
        let baseline = bottom + 10
        for (setter, y, size) in [(zh, baseline, zhHeight), (ja, baseline + zhHeight + 5, jaHeight)] {
            let region = CGPath(rect: CGRect(x: x, y: y, width: textWidth, height: size), transform: nil)
            CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), region, nil), ctx)
        }
        return ctx.makeImage()
    }

    static func savePreview(artwork: PetArtwork, to path: String) -> Bool {
        let scale: CGFloat = 2
        let viewport = CGRect(x: 0, y: 0, width: 1150, height: 950)
        guard let placement = PetPlacement(visible: viewport, windowHeight: viewport.height),
              let ctx = CGContext(data: nil, width: Int(ceil(placement.panel.width * scale)),
                                  height: Int(ceil(placement.panel.height * scale)), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        let scene = PetScene(artwork: artwork, scale: scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scene.place(placement)
        scene.greet(with: PetLine.all[0], at: 0)
        scene.update(at: 0.27, avoiding: false, reduceMotion: false)
        CATransaction.commit()
        ctx.scaleBy(x: scale, y: scale)
        scene.root.render(in: ctx)
        guard let image = ctx.makeImage(), let destination = CGImageDestinationCreateWithURL(
            URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }
}

@MainActor
final class PetPanel: NSPanel {
    private final class ClickView: NSView {
        var character = CGRect.zero
        var armed = false
        var onPointerEvent: ((NSEvent) -> Void)?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            super.resetCursorRects()
            if armed { addCursorRect(character, cursor: .pointingHand) }
        }

        override func mouseDown(with event: NSEvent) { onPointerEvent?(event) }
        override func mouseDragged(with event: NSEvent) { onPointerEvent?(event) }
        override func mouseUp(with event: NSEvent) { onPointerEvent?(event) }
        override func rightMouseDown(with event: NSEvent) { onPointerEvent?(event) }
    }

    private struct Press {
        let down: CGPoint
        let startingOffset: CGPoint
        var dragOffset: CGPoint?
    }

    private let artwork: PetArtwork
    private let scene: PetScene
    private let clickView = ClickView()
    private var directInteraction = false
    private var interactive = false
    private var displayedPlacement: PetPlacement?
    private var press: Press?
    private var lastLine: PetLine?
    private var lineDeck: [PetLine] = []
    private var voice: AVAudioPlayer?
    private let requestGreeting: () -> Void
    private let requestSettings: (NSPoint) -> Void
    private let savePosition: (CGPoint) -> Void

    init(artwork: PetArtwork, onGreeting: @escaping () -> Void, onSettings: @escaping (NSPoint) -> Void,
         onPositionSaved: @escaping (CGPoint) -> Void) {
        self.artwork = artwork
        scene = PetScene(artwork: artwork, scale: NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        requestGreeting = onGreeting
        requestSettings = onSettings
        savePosition = onPositionSaved
        super.init(contentRect: CGRect(x: 0, y: 0, width: 360, height: 220), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue + 1)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        isExcludedFromWindowsMenu = true
        clickView.wantsLayer = true
        contentView = clickView
        clickView.layer?.addSublayer(scene.root)
        clickView.onPointerEvent = { [weak self] event in self?.handlePointer(event) }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func display(_ base: PetPlacement, at time: TimeInterval, blend: CGFloat, interactive: Bool, direct: Bool) {
        self.interactive = interactive
        directInteraction = direct
        if !interactive { cancelPress() }
        let placement = press?.dragOffset.flatMap { base.repositioned(to: $0) } ?? base
        if frame != placement.panel { setFrame(placement.panel, display: true) }
        guard frame == placement.panel else {
            hide()
            return
        }
        displayedPlacement = placement
        let pointer = NSEvent.mouseLocation
        let point = convertPoint(fromScreen: pointer)
        let armed = interactive && (press != nil || direct || NSEvent.modifierFlags.contains(.option))
        let hovering = placement.character.contains(point)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scene.place(placement)
        scene.update(at: time, avoiding: interactive && hovering && !armed,
                     reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        CATransaction.commit()

        let cursorBounds = placement.character.insetBy(dx: -3, dy: -6)
        if clickView.character != cursorBounds {
            clickView.character = cursorBounds
            invalidateCursorRects(for: clickView)
        }
        setClickThrough(press == nil && !(armed && artwork.containsInk(at: point, in: scene.movingCharacter)))
        alphaValue = blend
        if !isVisible { orderFrontRegardless() }
    }

    func greet(at time: TimeInterval, sound: Bool) {
        if lineDeck.isEmpty {
            var reshuffled = PetLine.all.shuffled()
            if reshuffled.count > 1, reshuffled.last == lastLine {
                reshuffled.swapAt(0, reshuffled.count - 1)
            }
            lineDeck = reshuffled
        }
        guard let line = lineDeck.popLast() else { return }
        lastLine = line
        scene.greet(with: line, at: time)
        silence()
        guard sound, let url = Bundle.main.url(forResource: line.resource, withExtension: "m4a", subdirectory: "voices") else { return }
        voice = try? AVAudioPlayer(contentsOf: url)
        voice?.volume = 0.78
        voice?.play()
    }

    func silence() {
        voice?.stop()
        voice = nil
    }

    func hide() {
        interactive = false
        cancelPress()
        displayedPlacement = nil
        setClickThrough(true)
        scene.reset()
        silence()
        orderOut(nil)
    }

    private func setClickThrough(_ passthrough: Bool) {
        guard ignoresMouseEvents != passthrough else { return }
        ignoresMouseEvents = passthrough
        clickView.armed = !passthrough
        invalidateCursorRects(for: clickView)
        if !passthrough { NSCursor.pointingHand.set() }
    }

    func cancelPress() { press = nil }

    private func handlePointer(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            beginPress(with: event)
        case .leftMouseDragged:
            updateDrag(to: convertPoint(toScreen: event.locationInWindow))
        case .leftMouseUp:
            guard press != nil else { return }
            updateDrag(to: convertPoint(toScreen: event.locationInWindow))
            guard let finished = press else { return }
            cancelPress()
            if finished.dragOffset != nil, let displayedPlacement {
                savePosition(displayedPlacement.offset)
            } else {
                requestGreeting()
            }
        default: break
        }
    }

    private func beginPress(with event: NSEvent) {
        let point = clickView.convert(event.locationInWindow, from: nil)
        guard interactive, directInteraction || event.modifierFlags.contains(.option),
              let displayedPlacement, artwork.containsInk(at: point, in: scene.movingCharacter) else { return }
        let screenPoint = convertPoint(toScreen: event.locationInWindow)
        if event.type == .rightMouseDown || event.modifierFlags.contains(.control) {
            requestSettings(screenPoint)
        } else {
            press = Press(down: screenPoint, startingOffset: displayedPlacement.offset)
            setClickThrough(false)
        }
    }

    private func updateDrag(to point: CGPoint) {
        guard var press, let displayedPlacement else { return }
        let delta = CGPoint(x: point.x - press.down.x, y: point.y - press.down.y)
        guard press.dragOffset != nil || hypot(delta.x, delta.y) > 5 else { return }
        let moved = CGPoint(x: press.startingOffset.x - delta.x, y: press.startingOffset.y + delta.y)
        guard moved != press.dragOffset else { return }
        press.dragOffset = moved
        self.press = press
        display(displayedPlacement, at: ProcessInfo.processInfo.systemUptime, blend: alphaValue,
                interactive: interactive, direct: directInteraction)
    }
}
