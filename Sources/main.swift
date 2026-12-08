import AppKit
import AVFoundation
import ImageIO
import QuartzCore
import UniformTypeIdentifiers

private let orcaBundleID = "com.stablyai.orca"

struct OrcaWindow: Equatable {
    let number: Int
    let frame: NSRect

    static func frontWindow(pid: pid_t) -> OrcaWindow? {
        let mainDisplay = CGMainDisplayID()
        let screenKey = NSDeviceDescriptionKey("NSScreenNumber")
        guard let primary = NSScreen.screens.first(where: {
            ($0.deviceDescription[screenKey] as? NSNumber)?.uint32Value == mainDisplay
        }), let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return nil }
        let candidates = windows.compactMap { window -> (target: OrcaWindow, info: [String: Any])? in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  (window[kCGWindowIsOnscreen as String] as? Bool) != false,
                  (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0.05,
                  let number = (window[kCGWindowNumber as String] as? NSNumber)?.intValue,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  rect.width >= 80, rect.height >= 60 else { return nil }
            let frame = CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY,
                               width: rect.width, height: rect.height)
            return (OrcaWindow(number: number, frame: frame), window)
        }
        guard let index = candidates.firstIndex(where: { $0.target.frame.width >= 520 && $0.target.frame.height >= 340 })
        else { return nil }
        let main = candidates[index]
        let mainTitle = windowTitle(main.info)
        for candidate in candidates.prefix(index) {
            let frame = candidate.target.frame
            let overlap = frame.intersection(main.target.frame)
            // Chromium can place an untitled auxiliary surface ahead of the main
            // window in a fullscreen Space. A small window needs its own visible title
            // and must actually overlap the main window before it can block the overlay.
            guard candidate.info[kCGWindowIsOnscreen as String] as? Bool == true,
                  let title = windowTitle(candidate.info), title != mainTitle,
                  !overlap.isNull, overlap.width * overlap.height >= frame.width * frame.height * 0.5
            else { continue }
            return nil
        }
        return main.target
    }

    private static func windowTitle(_ info: [String: Any]) -> String? {
        guard let title = (info[kCGWindowName as String] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !title.isEmpty else { return nil }
        return title
    }

    static func fillsScreen(_ frame: NSRect) -> Bool {
        NSScreen.screens.contains { screen in
            let bounds = screen.frame
            // Allow the title/notch inset of native fullscreen windows.
            return abs(frame.minX - bounds.minX) <= 16 && abs(frame.maxX - bounds.maxX) <= 16
                && abs(frame.minY - bounds.minY) <= 16 && abs(frame.maxY - bounds.maxY) <= bounds.height * 0.045
        }
    }

    static func visibleArea(in frame: NSRect) -> NSRect? {
        // Choose the largest on-screen part so moving across displays cannot
        // leave the accent stranded outside the visible Orca window.
        NSScreen.screens.map { frame.intersection($0.visibleFrame) }
            .filter { !$0.isNull }
            .max { $0.width * $0.height < $1.width * $1.height }
    }

    static func backgroundFrame(in frame: NSRect) -> NSRect? {
        guard let visible = visibleArea(in: frame), visible.width >= 480, visible.height >= 300 else { return nil }

        let width = min(450, visible.width * 0.32)
        let height = min(510, visible.height * 0.54)
        let rightInset = min(24, visible.width * 0.025)
        let bottomInset = max(55, visible.height * 0.16)
        return NSRect(x: (visible.maxX - rightInset - width).rounded(.up),
                      y: (visible.minY + bottomInset).rounded(.up),
                      width: width.rounded(.down), height: height.rounded(.down))
    }
}

enum CompanionMode: Int, CaseIterable {
    case pet, watermark, off

    var title: String {
        switch self {
        case .pet: return "Q 版桌宠（默认）"
        case .watermark: return "柔和水印"
        case .off: return "关闭"
        }
    }
}

struct Preferences {
    private let defaults = UserDefaults.standard
    static let opacityLevels = [8, 12, 17, 24, 32, 40, 48]
    static let defaultOpacity = 0.24

    var startup: Bool {
        get { defaults.object(forKey: "startup") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "startup") }
    }

    var introSound: Bool {
        get { defaults.object(forKey: "introSound") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "introSound") }
    }

    var companionMode: CompanionMode {
        get { CompanionMode(rawValue: defaults.integer(forKey: "companionMode")) ?? .pet }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "companionMode") }
    }

    var directPetInteraction: Bool {
        get { defaults.bool(forKey: "directPetInteraction") }
        nonmutating set { defaults.set(newValue, forKey: "directPetInteraction") }
    }

    var petOffset: CGPoint? {
        get {
            guard let values = defaults.array(forKey: "petOffset") as? [Double],
                  values.count == 2, values.allSatisfy(\.isFinite) else { return nil }
            return CGPoint(x: values[0], y: values[1])
        }
        nonmutating set {
            if let newValue {
                defaults.set([Double(newValue.x), Double(newValue.y)], forKey: "petOffset")
            } else {
                defaults.removeObject(forKey: "petOffset")
            }
        }
    }

    var opacity: CGFloat {
        get {
            let value = defaults.object(forKey: "opacity") as? Double ?? Self.defaultOpacity
            return min(0.48, max(0.06, value))
        }
        nonmutating set { defaults.set(newValue, forKey: "opacity") }
    }
}

private final class StartupClickView: NSView {
    var onSkip: (() -> Void)?
    var skipBounds: (() -> NSRect)?
    var onHover: ((Bool) -> Void)?
    private var pointerTracking: NSTrackingArea?
    private var hoveringSkip = false

    override var acceptsFirstResponder: Bool { onSkip != nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        super.resetCursorRects()
        if onSkip != nil { addCursorRect(visibleRect, cursor: .pointingHand) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let pointerTracking { removeTrackingArea(pointerTracking) }
        guard onSkip != nil else {
            pointerTracking = nil
            return
        }
        let tracking = NSTrackingArea(rect: .zero,
                                      options: [.activeAlways, .inVisibleRect, .mouseEnteredAndExited, .mouseMoved],
                                      owner: self, userInfo: nil)
        addTrackingArea(tracking)
        pointerTracking = tracking
    }

    override func mouseEntered(with event: NSEvent) { updateHover(event.locationInWindow) }
    override func mouseMoved(with event: NSEvent) { updateHover(event.locationInWindow) }
    override func mouseExited(with event: NSEvent) { setHover(false) }

    override func mouseDown(with event: NSEvent) {
        onSkip?()
    }

    func refreshHover() {
        guard let window else { return }
        updateHover(window.mouseLocationOutsideOfEventStream)
    }

    func clearHover() {
        setHover(false)
    }

    private func updateHover(_ windowPoint: NSPoint) {
        let point = convert(windowPoint, from: nil)
        setHover(visibleRect.contains(point) && (skipBounds?().contains(point) ?? false))
    }

    private func setHover(_ hovered: Bool) {
        guard hovered != hoveringSkip else { return }
        hoveringSkip = hovered
        onHover?(hovered)
    }
}

final class Overlay: NSPanel {
    private let scene: ThemeScene
    private var skipPressed = false

    init(artwork: Artwork, layout: ThemeScene.Layout, onSkip: (() -> Void)? = nil) {
        scene = ThemeScene(artwork: artwork, scale: NSScreen.main?.backingScaleFactor ?? 2, layout: layout)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let view = StartupClickView(frame: NSRect(origin: .zero, size: frame.size))
        view.onSkip = onSkip
        if onSkip != nil {
            view.skipBounds = { [weak scene] in scene?.skipControlFrame ?? .zero }
            view.onHover = { [weak self] hovered in
                guard let self, !skipPressed else { return }
                scene.setSkipControl(hovered ? .hovered : .idle)
            }
            acceptsMouseMovedEvents = true
        }
        view.wantsLayer = true
        contentView = view
        if onSkip != nil {
            becomesKeyOnlyIfNeeded = false
            makeFirstResponder(view)
        }
        // The view owns its backing layer and its window-local coordinate space.
        // AppKit must never also reposition the independently laid-out scene.
        view.layer?.masksToBounds = true
        view.layer?.addSublayer(scene.root)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = onSkip == nil
        isReleasedWhenClosed = false
        animationBehavior = .none
        // Activating or clicking Orca reorders its normal-level windows.
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        isExcludedFromWindowsMenu = true
    }

    override var canBecomeKey: Bool { !ignoresMouseEvents }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if !ignoresMouseEvents, event.type == .keyDown, [36, 49, 53, 76].contains(event.keyCode),
           event.modifierFlags.intersection([.command, .option, .control]).isEmpty {
            if !event.isARepeat { (contentView as? StartupClickView)?.onSkip?() }
            return
        }
        super.sendEvent(event)
    }

    func showSkipFeedback() {
        skipPressed = true
        scene.setSkipControl(.pressed)
    }

    func resetSkipFeedback() {
        (contentView as? StartupClickView)?.clearHover()
        skipPressed = false
        scene.setSkipControl(.idle, animated: false)
    }

    func display(frame: NSRect, time: TimeInterval, startup: Double?, opacity: CGFloat,
                 video: CALayer? = nil, duration: Double = ThemeTiming.boot) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let frameChanged = self.frame != frame
        if frameChanged {
            setFrame(frame, display: true)
        }
        guard self.frame == frame, let view = contentView,
              let backingLayer = view.layer, scene.root.superlayer === backingLayer else {
            CATransaction.commit()
            orderOut(nil)
            return
        }

        if startup != nil, frameChanged || !isVisible {
            scene.root.cornerRadius = OrcaWindow.fillsScreen(frame) ? 0 : 12
        }
        scene.resize(view.bounds.size)
        scene.setVideoLayer(video)
        scene.update(time: time, startup: startup,
                     reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, duration: duration)
        CATransaction.commit()

        alphaValue = opacity
        let opening = !isVisible
        if opening {
            orderFrontRegardless()
            if canBecomeKey {
                resetSkipFeedback()
                makeKeyAndOrderFront(nil)
            }
        }
        if canBecomeKey && (opening || frameChanged) {
            invalidateCursorRects(for: view)
            (view as? StartupClickView)?.refreshHover()
        }
    }
}

@MainActor
final class Controller: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private enum RefreshRate: Double {
        case ambient = 30
        case startup = 60
    }

    private let artwork: Artwork
    private let workspace = NSWorkspace.shared
    private let prefs = Preferences()
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var showingSettingsMenu = false
    private var startupItem: NSMenuItem!
    private var soundItem: NSMenuItem!
    private var modeItems: [NSMenuItem] = []
    private var directPetItem: NSMenuItem!
    private var voiceLabel: NSMenuItem!
    private let voiceBookmarkKey = "introVoiceBookmark"
    private var voiceSelection: (filename: String, player: AVAudioPlayer)?
    private var voiceLoad: Task<Void, Never>?
    private var opacityItems: [NSMenuItem] = []
    private var videoLabels: [VideoSlot: NSMenuItem] = [:]
    private var media: [VideoSlot: VideoClip] = [:]
    private var mediaRequests: [VideoSlot: UUID] = [:]
    private var introVideo: VideoClip?

    private lazy var startupPanel = Overlay(artwork: artwork, layout: .startup) { [weak self] in
        self?.skipStartup()
    }
    private lazy var backgroundPanel = Overlay(artwork: artwork, layout: .background)
    private lazy var petPanel: PetPanel? = {
        guard let folder = Bundle.main.resourceURL, let pet = PetArtwork(folder: folder) else { return nil }
        return PetPanel(artwork: pet, onGreeting: { [weak self] in self?.greetPet() },
                        onSettings: { [weak self] point in self?.showSettingsMenu(at: point, besidePet: true) },
                        onPositionSaved: { [weak self] offset in self?.prefs.petOffset = offset })
    }()
    private var showingStartup = false
    private var showingBackground = false
    private var showingPet = false
    private var timer: Timer?
    private var refreshRate: RefreshRate?
    private var stopDisplayLink: (() -> Void)?
    private var displayID: UInt32?
    private var pendingLaunch: (pid: pid_t, until: TimeInterval)?
    private var boot: (pid: pid_t, started: TimeInterval)?
    private var previewStart: TimeInterval?
    private var previewPID: pid_t?
    private var skipAt: TimeInterval?
    private let introAudio: AVAudioPlayer?
    private var activeIntroAudio: AVAudioPlayer?
    private var placement: OrcaWindow?
    private var placementChangedAt = 0.0
    private var lastWindowSample = -Double.infinity
    private var sampledPID: pid_t?

    init(artwork: Artwork) {
        self.artwork = artwork
        let url = Bundle.main.url(forResource: "chino-intro", withExtension: "m4a")
        introAudio = url.flatMap { try? AVAudioPlayer(contentsOf: $0) }
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenu()
        restoreVideoSelections()
        restoreVoiceSelection()
        if CommandLine.arguments.dropFirst().contains("--preview-live") {
            preview()
        }
        let notifications = workspace.notificationCenter
        notifications.addObserver(self, selector: #selector(applicationLaunched(_:)),
                                  name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            notifications.addObserver(self, selector: #selector(focusChanged), name: name, object: nil)
        }
        notifications.addObserver(self, selector: #selector(activeSpaceChanged),
                                  name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(focusChanged),
                                                name: NSApplication.didChangeScreenParametersNotification, object: nil)
        refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let point = NSEvent.mouseLocation
        DispatchQueue.main.async { [weak self] in self?.showSettingsMenu(at: point) }
        return false
    }

    private func showSettingsMenu(at point: NSPoint, besidePet: Bool = false) {
        guard !showingSettingsMenu, let menu = status.menu else { return }
        showingSettingsMenu = true
        defer { showingSettingsMenu = false }
        syncMenu()
        menu.update()
        var origin = point
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main {
            let fullscreen = placement.map { $0.frame.intersects(screen.frame) && OrcaWindow.fillsScreen($0.frame) } ?? false
            let bounds = fullscreen ? screen.frame : screen.visibleFrame
            let topInset = fullscreen ? max(24, screen.safeAreaInsets.top + 6) : 24
            origin = Self.settingsMenuOrigin(for: point, menu: menu, in: bounds, topInset: topInset, besidePet: besidePet)
        }
        menu.popUp(positioning: nil, at: origin, in: nil)
    }

    private static func settingsMenuOrigin(for point: NSPoint, menu: NSMenu, in bounds: NSRect,
                                           topInset: CGFloat, besidePet: Bool) -> NSPoint {
        func submenuSpace(in menu: NSMenu) -> CGFloat {
            menu.items.compactMap(\.submenu).map { $0.size.width + submenuSpace(in: $0) }.max() ?? 0
        }
        let size = menu.size
        let top = bounds.maxY - topInset
        let lowestTop = bounds.minY + size.height + 20
        let left = bounds.minX + 12
        let right = max(left, bounds.maxX - size.width - submenuSpace(in: menu) - 24)
        let wantedX = besidePet ? point.x - size.width - 12 : point.x
        return NSPoint(x: min(right, max(left, wantedX)), y: min(top, max(lowestTop, point.y)))
    }

    private func setupMenu() {
        status.button?.image = NSImage(systemSymbolName: "cup.and.saucer",
                                       accessibilityDescription: "Orca · 雪夜咖啡馆")
        status.button?.toolTip = "Orca · 雪夜咖啡馆"
        let menu = NSMenu()
        let heading = NSMenuItem(title: "Orca · 雪夜咖啡馆", action: nil, keyEquivalent: "")
        menu.addItem(heading)
        add("打开 Orca", action: #selector(openOrca), to: menu)
        add("预览主题", action: #selector(preview), to: menu)
        menu.addItem(.separator())
        startupItem = add("启动动画", action: #selector(toggleStartup), to: menu)
        soundItem = add("主题声音", action: #selector(toggleSound), to: menu)
        let voiceMenu = NSMenu()
        voiceLabel = NSMenuItem(title: "内置音轨", action: nil, keyEquivalent: "")
        voiceMenu.addItem(voiceLabel)
        voiceMenu.addItem(.separator())
        add("选择配音…", action: #selector(chooseVoice), to: voiceMenu)
        add("恢复内置音轨", action: #selector(resetVoice), to: voiceMenu)
        let voiceItem = NSMenuItem(title: "开屏配音", action: nil, keyEquivalent: "")
        voiceItem.submenu = voiceMenu
        menu.addItem(voiceItem)
        let companionMenu = NSMenu()
        for mode in CompanionMode.allCases {
            let item = add(mode.title, action: #selector(setCompanionMode(_:)), to: companionMenu)
            item.tag = mode.rawValue
            modeItems.append(item)
        }
        companionMenu.addItem(.separator())
        directPetItem = add("直接点击桌宠互动", action: #selector(toggleDirectPet), to: companionMenu)
        add("重置桌宠位置", action: #selector(resetPetPosition), to: companionMenu)
        add("和智乃打招呼", action: #selector(greetPet), to: companionMenu)
        let opacityMenu = NSMenu()
        for amount in Preferences.opacityLevels {
            let item = add("\(amount)%", action: #selector(setOpacity(_:)), to: opacityMenu)
            item.tag = amount
            opacityItems.append(item)
        }
        let opacityItem = NSMenuItem(title: "水印浓度", action: nil, keyEquivalent: "")
        opacityItem.submenu = opacityMenu
        companionMenu.addItem(opacityItem)
        let companionItem = NSMenuItem(title: "主界面陪伴", action: nil, keyEquivalent: "")
        companionItem.submenu = companionMenu
        menu.addItem(companionItem)
        for slot in VideoSlot.allCases {
            let submenu = NSMenu()
            let label = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            submenu.addItem(label)
            videoLabels[slot] = label
            add("更换视频…", action: #selector(chooseVideo(_:)), to: submenu).tag = slot.rawValue
            add("恢复内置素材", action: #selector(resetVideo(_:)), to: submenu).tag = slot.rawValue
            let item = NSMenuItem(title: slot.title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            menu.addItem(item)
        }
        menu.addItem(.separator())
        add("退出主题", action: #selector(quit), to: menu)
        status.menu = menu
        syncMenu()
    }

    @discardableResult
    private func add(_ title: String, action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
        return item
    }

    private func syncMenu() {
        startupItem.state = prefs.startup ? .on : .off
        soundItem.state = prefs.introSound ? .on : .off
        modeItems.forEach { $0.state = $0.tag == prefs.companionMode.rawValue ? .on : .off }
        directPetItem.state = prefs.directPetInteraction ? .on : .off
        voiceLabel.title = voiceSelection?.filename ?? "内置音轨"
        for slot in VideoSlot.allCases {
            videoLabels[slot]?.title = media[slot]?.url.lastPathComponent ?? "内置动画"
        }
        for item in opacityItems {
            item.state = Int((prefs.opacity * 100).rounded()) == item.tag ? .on : .off
        }
    }

    private func restoreVoiceSelection() {
        guard let bookmark = UserDefaults.standard.data(forKey: voiceBookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withoutUI,
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return }
        loadVoice(url, persist: stale, reportErrors: false)
    }

    private func loadVoice(_ url: URL, persist: Bool, reportErrors: Bool) {
        voiceLoad?.cancel()
        voiceLoad = Task { @MainActor [weak self] in
            do {
                guard let chimes = Bundle.main.url(forResource: "chino-chimes", withExtension: "m4a") else {
                    throw IntroVoiceMix.MixError.missingChimes
                }
                let data = try await IntroVoiceMix.prepare(voice: url, chimes: chimes)
                try Task.checkCancellation()
                guard let self else { return }
                let player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue)
                if persist {
                    let bookmark = try url.bookmarkData()
                    UserDefaults.standard.set(bookmark, forKey: voiceBookmarkKey)
                }
                voiceSelection = (url.lastPathComponent, player)
                syncMenu()
            } catch {
                if reportErrors, !Task.isCancelled {
                    self?.showMessage("无法打开配音", error.localizedDescription)
                }
            }
        }
    }

    @objc private func chooseVoice() {
        let picker = NSOpenPanel()
        picker.title = "选择开屏配音"
        picker.allowedContentTypes = [.wav, .mp3, .mpeg4Audio]
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        picker.begin { [weak self] result in
            guard result == .OK, let url = picker.url else { return }
            self?.loadVoice(url, persist: true, reportErrors: true)
        }
    }

    @objc private func resetVoice() {
        voiceLoad?.cancel()
        voiceLoad = nil
        voiceSelection = nil
        UserDefaults.standard.removeObject(forKey: voiceBookmarkKey)
        syncMenu()
    }

    private func restoreVideoSelections() {
        for slot in VideoSlot.allCases {
            guard let bookmark = UserDefaults.standard.data(forKey: slot.preferenceKey) else { continue }
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withoutUI,
                                     relativeTo: nil, bookmarkDataIsStale: &stale) else { continue }
            loadVideo(url, slot: slot, persist: stale, reportErrors: false)
        }
    }

    private func loadVideo(_ url: URL, slot: VideoSlot, persist: Bool, reportErrors: Bool) {
        let request = UUID()
        mediaRequests[slot] = request
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let clip = try await VideoClip.load(url, for: slot)
                guard mediaRequests[slot] == request else { return }
                if persist {
                    let bookmark = try url.bookmarkData()
                    UserDefaults.standard.set(bookmark, forKey: slot.preferenceKey)
                }
                media[slot]?.pause()
                media[slot] = clip
                syncMenu()
                refresh()
            } catch {
                if reportErrors, mediaRequests[slot] == request {
                    showMessage("无法打开视频", error.localizedDescription)
                }
            }
        }
    }

    @objc private func chooseVideo(_ item: NSMenuItem) {
        guard let slot = VideoSlot(rawValue: item.tag) else { return }
        let picker = NSOpenPanel()
        picker.title = "更换" + slot.title
        picker.allowedContentTypes = [.mpeg4Movie, .quickTimeMovie]
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        picker.begin { [weak self] result in
            guard result == .OK, let url = picker.url else { return }
            self?.loadVideo(url, slot: slot, persist: true, reportErrors: true)
        }
    }

    @objc private func resetVideo(_ item: NSMenuItem) {
        guard let slot = VideoSlot(rawValue: item.tag) else { return }
        mediaRequests[slot] = nil
        media.removeValue(forKey: slot)?.pause()
        UserDefaults.standard.removeObject(forKey: slot.preferenceKey)
        syncMenu()
        refresh()
    }

    private var activeIntroVideo: VideoClip? {
        guard let introVideo, !introVideo.failed else { return nil }
        return introVideo
    }

    private var introDuration: Double { activeIntroVideo?.duration ?? ThemeTiming.boot }

    private func prepareIntro() {
        introVideo?.pause()
        introVideo = media[.intro]
        introVideo?.rewind()
        activeIntroAudio?.stop()
        activeIntroAudio = voiceSelection?.player ?? introAudio
        if showingStartup { startupPanel.resetSkipFeedback() }
    }

    private func introElapsed(wallTime: Double) -> Double {
        guard let video = activeIntroVideo else { return wallTime }
        if wallTime > video.duration + 3 { return video.duration }
        let elapsed = video.elapsed
        let endTolerance = min(0.025, video.duration * 0.08)
        return video.duration - elapsed < endTolerance ? video.duration : elapsed
    }

    @objc private func applicationLaunched(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == orcaBundleID else { return }
        if prefs.startup {
            pendingLaunch = (app.processIdentifier, now + 60)
        }
        focusChanged()
    }

    @objc private func focusChanged() {
        lastWindowSample = -Double.infinity
        refresh()
    }

    @objc private func activeSpaceChanged() {
        // Ordering in again lets moveToActiveSpace attach to the new fullscreen Space.
        hidePanels()
        placement = nil
        DispatchQueue.main.async { [weak self] in self?.focusChanged() }
    }

    @objc private func openOrca() {
        guard let url = workspace.urlForApplication(withBundleIdentifier: orcaBundleID) else {
            showMessage("找不到 Orca", "安装 Stably 的 Orca 桌面版后即可使用主题。")
            return
        }
        workspace.openApplication(at: url, configuration: .init()) { [weak self] _, error in
            if let error {
                DispatchQueue.main.async { self?.showMessage("无法打开 Orca", error.localizedDescription) }
            }
        }
    }

    private func showMessage(_ title: String, _ explanation: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = explanation
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc func preview() {
        boot = nil
        pendingLaunch = nil
        skipAt = nil
        prepareIntro()
        let front = workspace.frontmostApplication
        previewPID = front?.bundleIdentifier == orcaBundleID ? front?.processIdentifier : nil
        previewStart = now
        refresh()
    }

    private func skipStartup() {
        guard showingStartup, skipAt == nil else { return }
        startupPanel.showSkipFeedback()
        skipAt = now
        refresh()
    }

    @objc private func toggleSound() {
        prefs.introSound.toggle()
        if !prefs.introSound, showingPet { petPanel?.silence() }
        syncMenu()
        refresh()
    }

    @objc private func toggleStartup() {
        prefs.startup.toggle()
        if !prefs.startup {
            pendingLaunch = nil
            boot = nil
        }
        syncMenu()
        refresh()
    }

    @objc private func setCompanionMode(_ item: NSMenuItem) {
        guard let mode = CompanionMode(rawValue: item.tag) else { return }
        prefs.companionMode = mode
        syncMenu()
        refresh()
    }

    @objc private func toggleDirectPet() {
        prefs.directPetInteraction.toggle()
        syncMenu()
        refresh()
    }

    @objc private func resetPetPosition() {
        prefs.petOffset = nil
        if showingPet { petPanel?.cancelPress() }
        refresh()
    }

    @objc private func greetPet() {
        guard showingPet, !showingStartup else { return }
        petPanel?.greet(at: now, sound: prefs.introSound)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action != #selector(greetPet) || (showingPet && !showingStartup)
    }

    @objc private func setOpacity(_ item: NSMenuItem) {
        prefs.opacity = Double(item.tag) / 100
        syncMenu()
        refresh()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func displayTick() {
        refresh()
    }

    private func setRefreshRate(_ rate: RefreshRate?) {
        let screen = rate == .startup ? NSScreen.main : nil
        let screenID = (screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        guard rate != refreshRate || screenID != displayID else { return }

        stopDisplayLink?()
        stopDisplayLink = nil
        timer?.invalidate()
        timer = nil
        refreshRate = rate
        displayID = screenID
        guard let rate else { return }

        if #available(macOS 14.0, *), let screen {
            let link = screen.displayLink(target: self, selector: #selector(displayTick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            stopDisplayLink = { link.invalidate() }
        } else {
            let timer = Timer(timeInterval: 1 / rate.rawValue, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            timer.tolerance = rate == .ambient ? 0.004 : 0.001
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    private func stableOrcaWindow(pid: pid_t, at timestamp: TimeInterval,
                                  immediate: Bool = false) -> OrcaWindow? {
        if immediate || sampledPID != pid || timestamp - lastWindowSample >= 1.0 / 30.0 {
            lastWindowSample = timestamp
            sampledPID = pid
            let current = OrcaWindow.frontWindow(pid: pid)
            if current != placement {
                placementChangedAt = timestamp
                placement = current
            }
        }
        // Follow the first cold-start frame while Orca settles its bounds.
        return immediate || timestamp - placementChangedAt >= 0.18 ? placement : nil
    }

    private func previewFrame(at timestamp: TimeInterval) -> NSRect? {
        if let previewPID {
            return stableOrcaWindow(pid: previewPID, at: timestamp)?.frame
        }
        guard let area = NSScreen.main?.visibleFrame else { return nil }
        let size = NSSize(width: min(960, area.width * 0.82), height: min(540, area.height * 0.77))
        return NSRect(x: (area.midX - size.width / 2).rounded(),
                      y: (area.midY - size.height / 2).rounded(),
                      width: size.width.rounded(.down), height: size.height.rounded(.down))
    }

    private func refresh() {
        let timestamp = now
        let skipFinished = skipAt.map { timestamp - $0 >= ThemeTiming.skipFade } ?? false
        if let start = previewStart, timestamp - start < introDuration + 4, !skipFinished,
           previewPID == nil || workspace.frontmostApplication?.processIdentifier == previewPID {
            if let frame = previewFrame(at: timestamp) {
                let elapsed = introElapsed(wallTime: timestamp - start)
                show(in: frame, time: timestamp - start, startup: elapsed < introDuration ? elapsed : nil)
            } else {
                hidePanels()
            }
            setRefreshRate(.startup)
            return
        }
        if previewStart != nil {
            previewStart = nil
            previewPID = nil
            skipAt = nil
        }

        guard let app = workspace.frontmostApplication, app.bundleIdentifier == orcaBundleID else {
            placement = nil
            sampledPID = nil
            boot = nil
            skipAt = nil
            hidePanels()
            setRefreshRate(nil)
            return
        }

        let pid = app.processIdentifier
        if (pendingLaunch?.until ?? 0) < timestamp {
            pendingLaunch = nil
        }
        let justLaunched = prefs.startup && pendingLaunch?.pid == pid
        let settlingLaunch = boot.map { $0.pid == pid && timestamp - $0.started < 0.18 } ?? false
        if let window = stableOrcaWindow(pid: pid, at: timestamp, immediate: justLaunched || settlingLaunch) {
            if justLaunched {
                boot = (pid, timestamp)
                skipAt = nil
                pendingLaunch = nil
                prepareIntro()
            }
            let elapsed = boot.flatMap { $0.pid == pid ? timestamp - $0.started : nil }
            let startup = elapsed.map(introElapsed(wallTime:)).flatMap {
                $0 < introDuration && !(skipAt != nil && skipFinished) ? $0 : nil
            }
            if elapsed != nil && startup == nil {
                boot = nil
                skipAt = nil
            }
            show(in: window.frame, time: elapsed ?? timestamp, startup: startup)
        } else {
            hidePanels()
        }

        if showingStartup {
            setRefreshRate(.startup)
        } else {
            let needsTracking = prefs.companionMode != .off || pendingLaunch?.pid == pid || boot?.pid == pid
            setRefreshRate(needsTracking ? .ambient : nil)
        }
    }

    private func show(in frame: NSRect, time: Double, startup: Double?) {
        let normalFade = startup.map {
            let fade = min(ThemeTiming.fade, introDuration * 0.24)
            return ThemeTiming.ease(($0 - introDuration + fade) / fade)
        } ?? 1
        let skipFade = skipAt.map { ThemeTiming.ease((now - $0) / ThemeTiming.skipFade) } ?? 0
        let backgroundBlend = max(normalFade, skipFade)
        if prefs.companionMode == .watermark, backgroundBlend > 0,
           let area = OrcaWindow.backgroundFrame(in: frame) {
            let backgroundVideo = media[.background]
            let useVideo = backgroundVideo?.failed == false && !workspace.accessibilityDisplayShouldReduceMotion
            backgroundPanel.display(frame: area, time: time, startup: nil, opacity: prefs.opacity * backgroundBlend,
                                    video: useVideo ? backgroundVideo?.layer : nil)
            showingBackground = backgroundPanel.isVisible
            if showingBackground, useVideo { backgroundVideo?.play() } else { backgroundVideo?.pause() }
        } else {
            hideBackground()
        }
        if prefs.companionMode == .pet, backgroundBlend > 0, let visible = OrcaWindow.visibleArea(in: frame),
           let placement = PetPlacement(visible: visible, windowHeight: frame.height, offset: prefs.petOffset), let petPanel {
            petPanel.display(placement, at: now, blend: backgroundBlend, interactive: startup == nil,
                             direct: prefs.directPetInteraction)
            showingPet = petPanel.isVisible
        } else {
            hidePet()
        }
        if let startup, backgroundBlend < 1 {
            let video = activeIntroVideo
            startupPanel.display(frame: frame, time: time, startup: startup, opacity: 1 - backgroundBlend,
                                 video: video?.layer, duration: introDuration)
            showingStartup = startupPanel.isVisible
            if let video {
                video.setVolume(prefs.introSound ? Float(1 - backgroundBlend) : 0)
                if showingStartup { video.play() } else { video.pause() }
            } else {
                playIntroAudio(at: startup, fade: backgroundBlend)
            }
        } else {
            hideStartup(returnFocus: true)
        }
    }

    private func playIntroAudio(at elapsed: Double, fade: Double) {
        guard let introAudio = activeIntroAudio else { return }
        guard prefs.introSound, showingStartup, elapsed < introAudio.duration else {
            introAudio.stop()
            return
        }
        introAudio.volume = Float(1 - fade) * 0.7
        if !introAudio.isPlaying {
            introAudio.currentTime = elapsed
            introAudio.play()
        }
    }

    private func hideStartup(returnFocus: Bool = false) {
        introVideo?.pause()
        activeIntroAudio?.stop()
        guard showingStartup else { return }
        let front = workspace.frontmostApplication
        let restoreOrca = returnFocus && startupPanel.isKeyWindow && front?.bundleIdentifier == orcaBundleID
        showingStartup = false
        // AppKit releases the nonactivating panel's key focus when it orders out.
        startupPanel.orderOut(nil)
        if restoreOrca, let front {
            DispatchQueue.main.async { [weak self] in
                guard let self, !showingStartup,
                      workspace.frontmostApplication?.processIdentifier == front.processIdentifier else { return }
                front.activate(options: [])
            }
        }
    }

    private func hideBackground() {
        media[.background]?.pause()
        if showingBackground {
            backgroundPanel.orderOut(nil)
            showingBackground = false
        }
    }

    private func hidePet() {
        guard showingPet else { return }
        petPanel?.hide()
        showingPet = false
    }

    private func hidePanels() {
        hideBackground()
        hidePet()
        hideStartup()
    }
}

func savePreview(artwork: Artwork, at path: String, time: Double, layout: ThemeScene.Layout) -> Bool {
    let width = layout == .startup ? 1280 : 450
    let height = layout == .startup ? 720 : 510
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
    let scene = ThemeScene(artwork: artwork, scale: 1, layout: layout)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    scene.resize(CGSize(width: width, height: height))
    scene.update(time: time, startup: layout == .startup && time < ThemeTiming.boot ? time : nil, reduceMotion: false)
    CATransaction.commit()
    scene.root.render(in: context)
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL,
                                                             UTType.png.identifier as CFString, 1, nil) else { return false }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination)
}

if CommandLine.arguments.dropFirst().first == "--check-orca" {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: orcaBundleID)
    for app in apps {
        let window = OrcaWindow.frontWindow(pid: app.processIdentifier)
        print("Orca pid=\(app.processIdentifier) frontmost=\(app.isActive) window=\(String(describing: window))")
    }
    if apps.isEmpty { print("Orca is not running.") }
    exit(0)
}

if CommandLine.arguments.dropFirst().first == "--check-pet-voices" {
    let expected = Set(PetLine.all.map { $0.resource + ".m4a" })
    let voices = Bundle.main.resourceURL?.appendingPathComponent("voices", isDirectory: true)
    let files = voices.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
    let bundled = Set(files.filter { $0.hasSuffix(".m4a") })
    guard bundled == expected, expected.count == PetLine.all.count else {
        let missing = expected.subtracting(bundled).sorted().joined(separator: ", ")
        let extra = bundled.subtracting(expected).sorted().joined(separator: ", ")
        let message = "桌宠语音与代码清单不一致。缺少 [\(missing)]，多出 [\(extra)]。\n"
        FileHandle.standardError.write(Data(message.utf8))
        exit(1)
    }
    print("Verified \(bundled.count) mapped pet voice clips")
    exit(0)
}

if CommandLine.arguments.dropFirst().first == "--render-pet" {
    guard CommandLine.arguments.count == 3 else { exit(2) }
    guard let folder = Bundle.main.resourceURL, let pet = PetArtwork(folder: folder) else {
        FileHandle.standardError.write(Data("桌宠素材读取失败。\n".utf8))
        exit(1)
    }
    exit(MainActor.assumeIsolated { PetScene.savePreview(artwork: pet, to: CommandLine.arguments[2]) } ? 0 : 1)
}

guard let folder = Bundle.main.resourceURL,
      let artwork = Artwork(folder: folder) else {
    let detail = "主题素材读取失败，请从项目根目录重新运行 ./build.sh。"
    if CommandLine.arguments.count > 1 {
        FileHandle.standardError.write(Data("\(detail)\n".utf8))
    } else {
        _ = NSApplication.shared
        let alert = NSAlert()
        alert.messageText = detail
        alert.runModal()
    }
    exit(1)
}

if (3...4).contains(CommandLine.arguments.count), CommandLine.arguments[1] == "--render-preview" {
    let time = CommandLine.arguments.dropFirst(3).first.flatMap(Double.init) ?? 5.40
    guard time.isFinite, time >= 0 else { exit(2) }
    exit(savePreview(artwork: artwork, at: CommandLine.arguments[2], time: time, layout: .startup) ? 0 : 1)
}
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--render-background" {
    exit(savePreview(artwork: artwork, at: CommandLine.arguments[2], time: 3.7, layout: .background) ? 0 : 1)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let controller = Controller(artwork: artwork)
    app.delegate = controller
    app.run()
}
