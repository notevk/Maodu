import AppKit
import ServiceManagement
import QuartzCore

// A local, offline companion. No event monitors, microphone, network or ChatGPT APIs.
struct Pose: Equatable {
    let row: Int
    let column: Int
}

final class Artwork {
    static let counts = [6, 8, 8, 4, 5, 8, 6, 6, 6, 8, 8]
    let sheet: CGImage
    private var images: [PoseKey: NSImage] = [:]
    private var bitmaps: [PoseKey: NSBitmapImageRep] = [:]
    struct PoseKey: Hashable { let row: Int; let column: Int }
    init(url: URL) throws {
        guard let image = NSImage(contentsOf: url),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              cg.width == 1536, cg.height == 2288 else {
            throw NSError(domain: "Maodu", code: 1, userInfo: [NSLocalizedDescriptionKey: "Maodu’s artwork is missing or invalid. Please reinstall the complete app."])
        }
        sheet = cg
        for row in 0..<11 {
            for col in 0..<Self.counts[row] {
                let key = PoseKey(row: row, column: col)
                guard let crop = cg.cropping(to: CGRect(x: col * 192, y: row * 208, width: 192, height: 208)) else {
                    throw NSError(domain: "Maodu", code: 2)
                }
                images[key] = NSImage(cgImage: crop, size: NSSize(width: 192, height: 208))
                bitmaps[key] = NSBitmapImageRep(cgImage: crop)
            }
        }
    }
    func image(_ pose: Pose) -> NSImage { images[PoseKey(row: pose.row, column: pose.column)]! }
    func isOpaque(_ pose: Pose, point: NSPoint, size: NSSize) -> Bool {
        guard point.x >= 0, point.y >= 0, point.x < size.width, point.y < size.height else { return false }
        let x = min(191, Int(point.x / size.width * 192))
        let y = min(207, Int((1 - point.y / size.height) * 208))
        return (bitmaps[PoseKey(row: pose.row, column: pose.column)]?.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.08
    }
}

// Time-based playback skips forward after delays instead of accumulating timer drift.
struct Playback {
    var row = 0
    var started: TimeInterval = 0
    static let durations: [[TimeInterval]] = [
        [3.5, 0.12, 0.10, 0.13, 0.16, 1.4],
        Array(repeating: 0.12, count: 8), Array(repeating: 0.12, count: 8),
        [0.18, 0.22, 0.28, 0.24], [0.15, 0.13, 0.18, 0.14, 0.24],
        [0.18, 0.16, 0.16, 0.22, 0.22, 0.16, 0.16, 0.26],
        [0.26, 0.22, 0.24, 0.24, 0.24, 0.26],
        [0.24, 0.18, 0.22, 0.22, 0.22, 0.26],
        [0.24, 0.24, 0.24, 0.24, 0.24, 0.26]
    ]
    func duration() -> TimeInterval { Self.durations[row].reduce(0, +) }
    func pose(at now: TimeInterval) -> Pose {
        var elapsed = max(0, now - started)
        if row == 0 { elapsed = elapsed.truncatingRemainder(dividingBy: duration()) }
        for (i, duration) in Self.durations[row].enumerated() {
            if elapsed < duration { return Pose(row: row, column: i) }
            elapsed -= duration
        }
        return Pose(row: row, column: Artwork.counts[row] - 1)
    }
    mutating func play(_ row: Int, now: TimeInterval) { self.row = row; started = now }
}

final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class PetView: NSView {
    weak var controller: Companion?
    var artwork: Artwork!
    var pose = Pose(row: 0, column: 0) { didSet { if oldValue != pose { needsDisplay = true } } }
    var mouseStart: NSPoint?
    var windowStart: NSPoint?
    var dragging = false
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)
        NSGraphicsContext.current?.imageInterpolation = .high
        artwork.image(pose).draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1)
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        mouseStart = NSEvent.mouseLocation; windowStart = window?.frame.origin; dragging = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseStart, let origin = windowStart else { return }
        let now = NSEvent.mouseLocation
        if hypot(now.x - start.x, now.y - start.y) > 3 { dragging = true }
        if dragging { window?.setFrameOrigin(NSPoint(x: origin.x + now.x - start.x, y: origin.y + now.y - start.y)) }
    }
    override func mouseUp(with event: NSEvent) {
        if dragging { controller?.keepOnScreen(); controller?.savePosition() }
        else { controller?.play(3) }
        dragging = false; mouseStart = nil; windowStart = nil
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let controller else { return }
        NSMenu.popUpContextMenu(controller.makeMenu(), with: event, for: self)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

final class Companion: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var panel: PetPanel!
    var petView: PetView!
    var artwork: Artwork!
    var status: NSStatusItem!
    var timer: Timer?
    var playback = Playback()
    var nextGesture: TimeInterval = 0
    var lookStarted: TimeInterval?
    var isPaused = false
    var hidden = false
    var displaySleeping = false
    var pauseBegan: TimeInterval?
    var reduceMotion = false
    let testing = CommandLine.arguments.contains("--smoke-test") || Bundle.main.object(forInfoDictionaryKey: "MaoduSmokeTest") as? Bool == true
    var defaults: UserDefaults { testing ? UserDefaults(suiteName: "local.maodu.companion.smoke")! : .standard }
    var top: Bool { defaults.object(forKey: "alwaysOnTop") as? Bool ?? true }
    var allSpaces: Bool { defaults.object(forKey: "allSpaces") as? Bool ?? true }
    var playful: Bool { defaults.bool(forKey: "playful") }
    var size: CGFloat {
        let stored = defaults.double(forKey: "petWidth")
        return [120.0, 160.0, 192.0, 240.0].contains(stored) ? stored : 160
    }
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !testing {
            let copies = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "local.maodu.companion")
            if copies.contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
                NSApp.terminate(nil); return
            }
        }
        NSApp.setActivationPolicy(.accessory)
        do {
            guard let url = Bundle.main.url(forResource: "maodu-spritesheet", withExtension: "png") else {
                throw NSError(domain: "Maodu", code: 3, userInfo: [NSLocalizedDescriptionKey: "Missing Maodu artwork. Reinstall the complete Maodu.app."])
            }
            artwork = try Artwork(url: url)
        } catch {
            let alert = NSAlert(error: error); alert.runModal(); NSApp.terminate(nil); return
        }
        panel = PetPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size * 208 / 192), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.hidesOnDeactivate = false; panel.isFloatingPanel = true
        panel.isReleasedWhenClosed = false; panel.animationBehavior = .none
        panel.title = "Maodu"
        petView = PetView(frame: NSRect(origin: .zero, size: panel.frame.size))
        petView.artwork = artwork; petView.controller = self
        petView.autoresizingMask = [.width, .height]
        petView.setAccessibilityElement(true)
        petView.setAccessibilityLabel("Maodu, your desktop cat. Drag to move; click to wave; right-click for options.")
        panel.contentView = petView
        applyWindowOptions()
        if !testing, defaults.object(forKey: "positionX") != nil {
            panel.setFrameOrigin(NSPoint(x: defaults.double(forKey: "positionX"), y: defaults.double(forKey: "positionY")))
            keepOnScreen()
        } else { resetPosition() }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            button.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Maodu")
            button.toolTip = "Maodu — click for settings"
        }
        let menu = NSMenu(); menu.delegate = self; status.menu = menu
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(screenSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(screenWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(motionChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        playback.play(0, now: now); scheduleGesture()
        panel.orderFrontRegardless(); updateTimer()
        if testing { runSmokeTest() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        hidden = false; panel?.orderFrontRegardless(); updateTimer(); return false
    }
    func applyWindowOptions() {
        panel.level = top ? .floating : .normal
        panel.collectionBehavior = allSpaces ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary] : [.moveToActiveSpace, .fullScreenAuxiliary, .stationary]
    }
    func scheduleGesture() { nextGesture = now + Double.random(in: 18...38) }
    func updateTimer() {
        let shouldStop = hidden || isPaused || displaySleeping
        if shouldStop {
            if pauseBegan == nil { pauseBegan = now }
            timer?.invalidate(); timer = nil
            // Let the visible paused pet remain draggable. No polling while paused.
            panel?.ignoresMouseEvents = hidden
            return
        }
        if let pausedAt = pauseBegan {
            let elapsed = now - pausedAt
            playback.started += elapsed; nextGesture += elapsed
            if let began = lookStarted { lookStarted = began + elapsed }
            pauseBegan = nil
        }
        guard timer == nil else { return }
        let newTimer = Timer(timeInterval: 0.05, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        newTimer.tolerance = 0.02
        RunLoop.main.add(newTimer, forMode: .common); timer = newTimer
    }
    @objc func tick() {
        let time = now
        if !reduceMotion, let began = lookStarted {
            let index = Int(max(0, time - began) / 0.18)
            if index < 16 { petView.pose = Pose(row: 9 + index / 8, column: index % 8) }
            else { lookStarted = nil; playback.play(0, now: time); scheduleGesture() }
        } else if !reduceMotion {
            if playback.row != 0 && time - playback.started >= playback.duration() { playback.play(0, now: time) }
            if time >= nextGesture && playback.row == 0 && !petView.dragging {
                let choices = playful ? [3, 4, 6, 7, 8] : [6, 7, 8]
                playback.play(choices.randomElement()!, now: time); scheduleGesture()
            }
            petView.pose = playback.pose(at: time)
        }
        // Pass clicks through transparent pixels. This reads cursor position only;
        // it does not install global input monitors or request Accessibility access.
        if petView.mouseStart == nil {
            let mouse = NSEvent.mouseLocation
            let local = NSPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
            panel.ignoresMouseEvents = !artwork.isOpaque(petView.pose, point: local, size: petView.bounds.size)
        }
    }
    func play(_ row: Int) {
        guard !isPaused, !reduceMotion else { return }
        lookStarted = nil
        playback.play(row, now: now); petView.pose = playback.pose(at: now); scheduleGesture()
    }
    func savePosition() {
        guard !testing else { return }
        defaults.set(panel.frame.minX, forKey: "positionX"); defaults.set(panel.frame.minY, forKey: "positionY")
    }
    func keepOnScreen() {
        guard let panel, !NSScreen.screens.isEmpty else { return }
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.screens.max(by: {
            let a = $0.visibleFrame.intersection(panel.frame), b = $1.visibleFrame.intersection(panel.frame)
            return max(0, a.width) * max(0, a.height) < max(0, b.width) * max(0, b.height)
        })!
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: min(max(panel.frame.minX, frame.minX), frame.maxX - panel.frame.width), y: min(max(panel.frame.minY, frame.minY), frame.maxY - panel.frame.height)))
    }
    @objc func resetPosition() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.maxX - panel.frame.width - 32, y: area.minY + 24)); savePosition()
    }
    @objc func screenChanged() { keepOnScreen(); savePosition() }
    @objc func screenSleep() { displaySleeping = true; updateTimer() }
    @objc func screenWake() { displaySleeping = false; keepOnScreen(); updateTimer() }
    @objc func motionChanged() {
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        lookStarted = nil; playback.play(0, now: now); petView.pose = Pose(row: 0, column: 0)
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for item in makeMenu().items { item.menu?.removeItem(item); menu.addItem(item) }
    }
    func item(_ title: String, _ action: Selector?, checked: Bool? = nil, tag: Int = 0) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
        result.target = self; result.tag = tag
        if let checked { result.state = checked ? .on : .off }
        return result
    }
    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: "Maodu")
        let name = item("Maodu · 毛肚", nil); name.isEnabled = false; menu.addItem(name)
        menu.addItem(.separator())
        menu.addItem(item(hidden ? "Show Maodu" : "Hide Maodu", #selector(toggleVisibility)))
        menu.addItem(item(isPaused ? "Resume animations" : "Pause animations", #selector(togglePause)))
        menu.addItem(item("Wave hello", #selector(wave)))
        menu.addItem(item("Occasional playful jumps", #selector(togglePlayful), checked: playful))
        let sizes = item("Size", nil), sizeMenu = NSMenu()
        for (label, value) in [("Small",120), ("Medium",160), ("Original",192), ("Large",240)] {
            sizeMenu.addItem(item(label, #selector(changeSize(_:)), checked: Int(size) == value, tag: value))
        }
        sizes.submenu = sizeMenu; menu.addItem(sizes)
        menu.addItem(item("Always on top", #selector(toggleTop), checked: top))
        menu.addItem(item("Show on all desktops", #selector(toggleSpaces), checked: allSpaces))
        menu.addItem(item("Reset position", #selector(resetPosition)))
        menu.addItem(.separator())
        let loginStatus = SMAppService.mainApp.status
        let loginTitle = loginStatus == .requiresApproval ? "Launch at login (approval needed)" : "Launch at login"
        menu.addItem(item(loginTitle, #selector(toggleLogin), checked: loginStatus == .enabled))
        menu.addItem(item("Open Login Items settings…", #selector(openLoginSettings)))
        let previews = item("Preview original animations", nil), previewMenu = NSMenu()
        for (i, title) in ["Blink", "Run right (in place)", "Run left (in place)", "Wave", "Jump", "Droopy ears", "Curious paw", "Head tilt", "Look around"].enumerated() {
            previewMenu.addItem(item(title, #selector(preview(_:)), tag: i))
        }
        previewMenu.addItem(item("Sixteen look directions", #selector(lookPreview)))
        previews.submenu = previewMenu; menu.addItem(previews)
        if reduceMotion {
            let note = item("Reduce Motion is on in macOS", nil); note.isEnabled = false; menu.addItem(note)
        }
        menu.addItem(.separator())
        menu.addItem(item("About Maodu…", #selector(about)))
        menu.addItem(item("Quit Maodu", #selector(quit)))
        return menu
    }
    @objc func toggleVisibility() { hidden.toggle(); if hidden { panel.orderOut(nil) } else { panel.orderFrontRegardless() }; updateTimer() }
    @objc func togglePause() { isPaused.toggle(); updateTimer() }
    @objc func wave() { play(3) }
    @objc func preview(_ sender: NSMenuItem) { play(sender.tag) }
    @objc func togglePlayful() { defaults.set(!playful, forKey: "playful"); scheduleGesture() }
    @objc func changeSize(_ sender: NSMenuItem) {
        defaults.set(sender.tag, forKey: "petWidth")
        let old = panel.frame
        panel.setFrame(NSRect(x: old.midX - size / 2, y: old.minY, width: size, height: size * 208 / 192), display: true)
        keepOnScreen(); savePosition()
    }
    @objc func toggleTop() { defaults.set(!top, forKey: "alwaysOnTop"); applyWindowOptions() }
    @objc func toggleSpaces() { defaults.set(!allSpaces, forKey: "allSpaces"); applyWindowOptions() }
    @objc func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }
    @objc func toggleLogin() {
        guard !testing else { return }
        guard Bundle.main.bundleURL.path.hasPrefix("/Applications/") || Bundle.main.bundleURL.path.hasPrefix(NSHomeDirectory() + "/Applications/") else {
            message("Move Maodu to Applications first", "Quit Maodu, drag Maodu.app into Applications, reopen it, then turn on Launch at login."); return
        }
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            else { try SMAppService.mainApp.register() }
        } catch { message("Launch at login couldn’t be changed", error.localizedDescription + "\nYou can also add Maodu manually in System Settings → General → Login Items.") }
    }
    @objc func lookPreview() {
        guard !isPaused, !reduceMotion else { return }
        lookStarted = now
        scheduleGesture()
    }

    func message(_ title: String, _ detail: String) {
        let alert = NSAlert(); alert.messageText = title; alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true); alert.runModal()
    }
    @objc func about() {
        message("Maodu · 毛肚", "Your little silver tabby companion.\nVersion 1.0 · macOS 13 or later\n\nDrag Maodu to move him. Click to wave. Right-click him or use the paw in the menu bar for options.\n\nOriginal Maodu artwork: 73 poses. Runs entirely on your Mac, without ChatGPT, typing, voice, accounts or internet.\n\nThis personal build is ad-hoc signed, not Apple-notarized. Launch at login is optional and off until you enable it.")
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { timer?.invalidate(); savePosition() }

    func runSmokeTest() {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) { if !condition { failures.append(label) } }
        check(!panel.isOpaque && panel.backgroundColor == .clear, "transparent panel")
        check(panel.level == .floating, "floating level")
        check(!panel.canBecomeKey && !panel.canBecomeMain, "no focus stealing")
        check(panel.collectionBehavior.contains(.canJoinAllSpaces), "all desktops")
        for row in 0..<9 {
            var p = Playback(); p.play(row, now: 100)
            check(p.pose(at: 100) == Pose(row: row, column: 0), "row start \(row)")
            var elapsed = 0.0
            for (col, duration) in Playback.durations[row].enumerated() {
                check(p.pose(at: 100 + elapsed + duration / 2) == Pose(row: row, column: col), "timing \(row)/\(col)")
                elapsed += duration
            }
        }
        check(artwork.isOpaque(Pose(row: 0, column: 0), point: NSPoint(x: 80, y: 60), size: petView.bounds.size), "art hit test")
        check(!artwork.isOpaque(Pose(row: 0, column: 0), point: .zero, size: petView.bounds.size), "transparent hit test")
        panel.setFrameOrigin(NSPoint(x: -90000, y: -90000)); keepOnScreen()
        check(NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }), "off-screen recovery")
        resetPosition()
        for i in 0..<9 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 1.7) { [weak self] in self?.play(i) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 16) { [self] in
            isPaused = true; updateTimer(); check(timer == nil, "pause stops timer")
            isPaused = false; updateTimer(); check(timer != nil, "resume restarts timer")
            hidden = true; updateTimer(); check(timer == nil, "hidden stops timer")
            hidden = false; updateTimer()
            screenSleep(); check(timer == nil, "display sleep stops timer"); screenWake()
            check(makeMenu().items.contains(where: { $0.title == "Launch at login" || $0.title.contains("approval needed") }), "login setting")
            let output: [String: Any] = ["passed": failures.isEmpty, "failures": failures, "posesLoaded": Artwork.counts.reduce(0,+), "platform": ProcessInfo.processInfo.operatingSystemVersionString, "test": "native AppKit resource, playback, window, hit-testing and timer smoke test", "notTested": ["interactive dragging", "login registration", "Intel runtime", "other macOS releases", "notarization"]]
            var reportPath = Bundle.main.object(forInfoDictionaryKey: "MaoduSmokeReport") as? String
            if let index = CommandLine.arguments.firstIndex(of: "--test-report"), index + 1 < CommandLine.arguments.count { reportPath = CommandLine.arguments[index + 1] }
            if let reportPath, let data = try? JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: URL(fileURLWithPath: reportPath))
            }
            print(failures.isEmpty ? "MAODU_SMOKE_PASS" : "MAODU_SMOKE_FAIL \(failures)")
            NSApp.terminate(nil)
        }
    }
}

let app = NSApplication.shared
let companion = Companion()
app.delegate = companion
app.run()
