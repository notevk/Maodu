import Combine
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
    private var ghosts: [PoseKey:NSImage] = [:]
    func ghost(_ pose: Pose) -> NSImage {
        let key = PoseKey(row:pose.row,column:pose.column)
        if let cached = ghosts[key] { return cached }
        // Low-pass the 16 running silhouettes once. Bilinear reconstruction
        // softens the edges of the temporal trail without a per-frame filter.
        let original = image(pose)
        guard let cg = original.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let ctx = CGContext(data:nil,width:28,height:30,bitsPerComponent:8,bytesPerRow:112,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return original}
        ctx.interpolationQuality = .high
        ctx.draw(cg,in:CGRect(x:0,y:0,width:28,height:30))
        guard let small = ctx.makeImage() else {return original}
        let result = NSImage(cgImage:small,size:original.size)
        ghosts[key] = result
        return result
    }
    private var images: [PoseKey: NSImage] = [:]
    private var bitmaps: [PoseKey: NSBitmapImageRep] = [:]
    struct PoseKey: Hashable { let row: Int; let column: Int }
    init(url: URL) throws {
        guard let image = NSImage(contentsOf: url),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              cg.width == 1536, cg.height == 2288 else {
            throw NSError(domain: "Maodu", code: 1, userInfo: [NSLocalizedDescriptionKey: "Maodu’s artwork is missing or invalid. Please reinstall the complete app."])
        }
        sheet = try SpriteDecoder.decode(cg)
        let extra = try LifeAtlas.load(url.deletingLastPathComponent().appendingPathComponent("life.png"))
        for (i,tile) in extra.enumerated() {
            let key = PoseKey(row:11,column:i)
            images[key] = NSImage(cgImage:tile,size:NSSize(width:192,height:208))
            bitmaps[key] = NSBitmapImageRep(cgImage:tile)
        }
        for row in 0..<11 {
            for col in 0..<Self.counts[row] {
                let key = PoseKey(row: row, column: col)
                guard let crop = sheet.cropping(to: CGRect(x: col * 192, y: row * 208, width: 192, height: 208)) else {
                    throw NSError(domain: "Maodu", code: 2)
                }
                let display = try Appearance.seatedTone(crop,row:row)
                images[key] = NSImage(cgImage: display, size: NSSize(width: 192, height: 208))
                bitmaps[key] = NSBitmapImageRep(cgImage: crop)
            }
        }
    }
    func image(_ pose: Pose) -> NSImage { images[PoseKey(row: pose.row, column: pose.column)]! }
    private var detail = [PoseKey:NSImage]()
    private var recent = [PoseKey]()
    func displayImage(_ pose:Pose,width:CGFloat) -> NSImage {
        guard width >= 179.5 else {return image(pose)}
        let key = PoseKey(row:pose.row,column:pose.column)
        recent.removeAll {$0 == key}
        recent.append(key)
        if let cached = detail[key] {return cached}
        if recent.count > 32 {detail.removeValue(forKey:recent.removeFirst())}
        let frame = DisplayDetail.regular(image(pose))
        detail[key] = frame
        return frame
    }
    func isOpaque(_ pose: Pose, point: NSPoint, size: NSSize) -> Bool {
        guard point.x >= 0, point.y >= 0, point.x < size.width, point.y < size.height else { return false }
        if pose.row == 11 {
            let x = min(312,Int(point.x/size.width*313))
            let y = min(312,Int((1-point.y/size.height)*313))
            return (bitmaps[PoseKey(row:11,column:pose.column)]?.colorAt(x:x,y:y)?.alphaComponent ?? 0) > 0.08
        }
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
    mutating func run(_ direction: Int, began: Bool, now: TimeInterval) {
        // The two rows are mirrored and have identical footfall timings.
        if began || !(1...2).contains(row) { started = now }
        row = direction
    }
    func duration() -> TimeInterval { Self.durations[row].reduce(0, +) }
    func pose(at now: TimeInterval, looping: Bool = false) -> Pose {
        var elapsed = max(0, now - started)
        if row == 0 || looping { elapsed = elapsed.truncatingRemainder(dividingBy: duration()) }
        for (i, duration) in Self.durations[row].enumerated() {
            if elapsed < duration { return Pose(row: row, column: i) }
            elapsed -= duration
        }
        return Pose(row: row, column: Artwork.counts[row] - 1)
    }
    mutating func play(_ row: Int, now: TimeInterval) { self.row = row; started = now }
}

// Keep placement and facing decisions independent of mouse-event frequency.
struct DragSession {
    private(set) var start: NSPoint?
    private var origin: NSPoint = .zero
    private var directionAnchorX: CGFloat = 0
    private(set) var isDragging = false
    private(set) var runningRow = 1
    struct Update {
        let origin: NSPoint
        let runningRow: Int
        let began: Bool
    }
    mutating func begin(at point: NSPoint, windowOrigin: NSPoint) {
        start = point; origin = windowOrigin; directionAnchorX = point.x
        isDragging = false
    }
    mutating func move(to point: NSPoint) -> Update? {
        guard let start else { return nil }
        let dx = point.x - start.x, dy = point.y - start.y
        guard isDragging || hypot(dx, dy) > 3 else { return nil }
        let began = !isDragging
        isDragging = true
        let horizontalMovement = point.x - directionAnchorX
        if abs(horizontalMovement) >= 2 {
            runningRow = horizontalMovement > 0 ? 1 : 2
            directionAnchorX = point.x
        }
        return Update(origin: NSPoint(x: origin.x + dx, y: origin.y + dy), runningRow: runningRow, began: began)
    }
    @discardableResult mutating func end() -> Bool {
        let moved = isDragging
        start = nil; isDragging = false
        return moved
    }
}

final class PetPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class PetView: NSView {
    weak var controller: Companion?
    var artwork: Artwork!
    var peekImage: NSImage?
    var headFraction: CGFloat = 0
    var peekEdge: ScreenEdge?
    var edgeClip: NSRect?
    var habit:Habit?
    var motion:Float = 0 {didSet { if motion != oldValue {needsDisplay = true} }}
    var headBob: CGFloat = 0
    var pose = Pose(row: 0, column: 0) { didSet { if oldValue != pose { needsDisplay = true } } }
    var dragSession = DragSession()
    var mouseStart: NSPoint? { dragSession.start }
    var dragging: Bool { dragSession.isDragging }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using: .copy)
        PetRenderer.draw(artwork: artwork, pose: pose, peek: peekImage, headFraction: headFraction,
                         edge: peekEdge, clip: edgeClip, bounds: bounds, bob: headBob, habit:habit, motion:motion)
    }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        beginPlacement(at: NSEvent.mouseLocation)
    }
    override func mouseDragged(with event: NSEvent) {
        movePlacement(to: NSEvent.mouseLocation)
    }
    override func mouseUp(with event: NSEvent) {
        finishPlacement()
    }
    func beginPlacement(at point: NSPoint) {
        guard let window else { return }
        controller?.finishZoom(restore:false)
        controller?.stopTrip()
        controller?.bringOutOfHiding()
        controller?.touch.begin(point,frame:window.frame,time:ProcessInfo.processInfo.systemUptime)
        dragSession.begin(at: point, windowOrigin: window.frame.origin)
        window.ignoresMouseEvents = false
    }
    func movePlacement(to point: NSPoint) {
        guard let update = dragSession.move(to: point) else { return }
        controller?.touch.move(point.x,at:ProcessInfo.processInfo.systemUptime)
        window?.setFrameOrigin(update.origin)
        controller?.dragMoved(row: update.runningRow, began: update.began)
    }
    func finishPlacement() {
        controller?.releaseTouch(moved:dragSession.end())
    }
    override func rightMouseDown(with event: NSEvent) {
        guard let controller else { return }
        NSMenu.popUpContextMenu(controller.makeMenu(), with: event, for: self)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}

final class Companion: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(goCrazyNow) || item.action == #selector(chooseHabit(_:)) || item.action == #selector(wakePet) { return !isPaused && !reduceMotion && !hidden && !displaySleeping }
        return item.action != nil || item.submenu != nil
    }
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
    var curiosity = Curiosity()
    var curious = UserDefaults.standard.object(forKey: "curious") as? Bool ?? true
    var clickThrough = false
    var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
    var displaySleeping = false
    var pauseBegan: TimeInterval?
    var reduceMotion = false
    let objectWillChange = Combine.ObservableObjectPublisher()
    var nature = Temperament.classic
    var together = Date()
    var quietUntil:Date?
    var settingsWindow:NSWindow?
    var routine = Routine()
    var secrets = Secrets()
    var simulateSecrets = false
    var touch = Touch()
    var touchEnabled = true
    var moment:Moment?
    var zoom: Zoomies?
    var trail: PetPanel?
    var trip: Outing?
    var homeX: CGFloat?
    var nextTrip = Double.infinity
    var frequency = 2
    var radius = 3
    var edgeDock: EdgeDock?
    let testing = CommandLine.arguments.contains("--smoke-test") || Bundle.main.object(forInfoDictionaryKey: "MaoduSmokeTest") as? Bool == true
    var defaults: UserDefaults { testing ? UserDefaults(suiteName: "local.maodu.companion.smoke")! : .standard }
    var top: Bool { defaults.object(forKey: "alwaysOnTop") as? Bool ?? true }
    var allSpaces: Bool { defaults.object(forKey: "allSpaces") as? Bool ?? true }
    var playful: Bool { defaults.bool(forKey: "playful") }
    var edgePeekEnabled: Bool { defaults.object(forKey: "edgePeek") as? Bool ?? true }
    var size: CGFloat {
        let stored = defaults.double(forKey: "petWidth")
        return PetSize.width(stored)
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
        guard let peekURL = Bundle.main.url(forResource: "maodu-peek", withExtension: "png"),
              let peekImage = NSImage(contentsOf: peekURL) else {
            let error = NSError(domain: "Maodu", code: 4, userInfo: [NSLocalizedDescriptionKey: "The peekaboo artwork is missing. Please reinstall the complete Maodu.app."])
            NSAlert(error: error).runModal(); NSApp.terminate(nil); return
        }
        petView.peekImage = peekImage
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
        loadCompanion()
        playback.play(0, now: now); scheduleGesture()
        homeX = panel.frame.minX
        secrets.enabled = defaults.object(forKey:"secretLife") as? Bool ?? true
        routine.enabled = !testing && (defaults.object(forKey:"dayEnabled") as? Bool ?? true)
        routine.midnight = defaults.bool(forKey:"midnight")
        routine.lastMorning = defaults.string(forKey:"lastMorning") ?? ""
        routine.lastDash = defaults.string(forKey:"lastDash") ?? ""
        routine.hour = Calendar.current.component(.hour,from:Date())
        routine.nextActivity = now + 55*nature.pace
        touchEnabled = defaults.object(forKey:"touchEnabled") as? Bool ?? true
        frequency = defaults.object(forKey:"tripFrequency") as? Int ?? 2
        radius = defaults.object(forKey:"tripRadius") as? Int ?? 3
        rest()
        panel.orderFrontRegardless(); updateTimer()
        if testing { runSmokeTest() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        hidden = false; bringOutOfHiding(); panel?.orderFrontRegardless(); updateTimer(); return false
    }
    func applyWindowOptions() {
        if zoom != nil { finishZoom() }
        panel.level = top ? .floating : .normal
        panel.collectionBehavior = allSpaces ? [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary] : [.moveToActiveSpace, .fullScreenAuxiliary, .stationary]
    }
    func scheduleGesture() { nextGesture = now + Double.random(in: 18...38)*nature.pace }
    func updateTimer() {
        let shouldStop = hidden || (isPaused && edgeDock == nil) || displaySleeping
        if shouldStop {
            secrets.reset()
            touch = Touch()
            stopTrip()
            curiosity = Curiosity()
            if pauseBegan == nil { pauseBegan = now }
            timer?.invalidate(); timer = nil
            // Let the visible paused pet remain draggable. No polling while paused.
            panel?.ignoresMouseEvents = hidden || clickThrough
            return
        }
        if let pausedAt = pauseBegan {
            let elapsed = now - pausedAt
            playback.started += elapsed; nextGesture += elapsed
            if let began = lookStarted { lookStarted = began + elapsed }
            edgeDock?.shiftClock(by: elapsed)
            rest()
            pauseBegan = nil
        }
        guard timer == nil else { return }
        let newTimer = Timer(timeInterval: zoom == nil ? 0.05 : 1.0/60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        newTimer.tolerance = zoom == nil ? 0.02 : 0.002
        RunLoop.main.add(newTimer, forMode: .common); timer = newTimer
        RunLoop.main.add(newTimer, forMode: .eventTracking)
    }
    @objc func tick() {
        advance(at: now, pointer: NSEvent.mouseLocation)
    }
    func advance(at time: TimeInterval, pointer: NSPoint) {
        if quietUntil != nil {expireQuiet(Date())}
        let edgeHandled = updateEdgeDock(at: time, pointer: pointer)
        if edgeHandled {
            // Edge playback owns the pose until the pop-out completes.
        } else if !reduceMotion, !isPaused, processLife(time,pointer) {
            // Direct contact and one-shot actions own the pose.
        } else if !reduceMotion, !isPaused, petView.dragging {
            petView.pose = playback.pose(at: time, looping: true)
        } else if zoom != nil {
            animateZoom(time)
        } else if !reduceMotion, !isPaused, let began = lookStarted {
            let index = Int(max(0, time - began) / 0.18)
            if index < 16 { petView.pose = Pose(row: 9 + index / 8, column: index % 8) }
            else { lookStarted = nil; playback.play(0, now: time); scheduleGesture() }
        } else if !reduceMotion, !isPaused, quietUntil == nil, checkDay(time,pointer) {
            // Local routine never interrupts a direct gesture.
        } else if !reduceMotion, !isPaused, walk(at:time,pointer:pointer) {
            // The outing owns position and pose until interrupted.
        } else if !reduceMotion, !isPaused {
            if playback.row != 0 && time - playback.started >= playback.duration() { playback.play(0, now: time) }
            let attention = quietUntil == nil && curious && !clickThrough && playback.row == 0 && petView.mouseStart == nil
                ? curiosity.update(at: time, pointer: pointer, frame: panel.frame) : nil
            if quietUntil == nil && attention == nil && time >= nextGesture && playback.row == 0 && petView.mouseStart == nil {
                let choices = playful ? [3, 4, 6, 7, 8] : [6, 7, 8]
                playback.play(choices.randomElement()!, now: time); scheduleGesture()
            }
            petView.pose = attention ?? playback.pose(at: time)
        }
        // Pass clicks through transparent pixels. This reads cursor position only;
        // it does not install global input monitors or request Accessibility access.
        if !clickThrough && petView.mouseStart == nil {
            let mouse = pointer
            let local = NSPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
            if let dock = edgeDock {
                panel.ignoresMouseEvents = !dock.workspace.contains(mouse) || !panel.frame.contains(mouse)
            } else {
                panel.ignoresMouseEvents = !artwork.isOpaque(petView.pose, point: local, size: petView.bounds.size)
            }
        }
    }
    func resetAttention() {
        curiosity = Curiosity()
        if !isPaused && !reduceMotion && edgeDock == nil && lookStarted == nil && playback.row == 0 {
            petView.pose = playback.pose(at: now)
        }
    }
    @objc func toggleCuriosity() {
        stopTrip()
        curious.toggle()
        defaults.set(curious, forKey: "curious")
        resetAttention()
    }
    func play(_ row: Int) {
        stopTrip()
        resetAttention()
        guard !isPaused, !reduceMotion else { return }
        if edgeDock != nil { bringOutOfHiding() }
        lookStarted = nil
        playback.play(row, now: now); petView.pose = playback.pose(at: now); scheduleGesture()
    }
    func dragMoved(row: Int, began: Bool) {
        if touch.lifted {return}
        guard !isPaused, !reduceMotion else { return }
        lookStarted = nil
        playback.run(row, began: began, now: now)
        // Also render from drag events, so playback stays responsive during tracking.
        petView.pose = playback.pose(at: now, looping: true)
    }
    func dragFinished() {
        resetAttention()
        lookStarted = nil
        playback.play(0, now: now); scheduleGesture()
        if !isPaused, !reduceMotion { petView.pose = Pose(row: 0, column: 0) }
        if !tryDockAtEdge() { keepOnScreen() }
        homeX = edgeDock?.expandedFrame.minX ?? panel.frame.minX
        savePosition()
    }
    func screenForPet() -> NSScreen? {
        let center = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
        return NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.screens.max(by: {
            let a = $0.frame.intersection(panel.frame), b = $1.frame.intersection(panel.frame)
            return max(0, a.width) * max(0, a.height) < max(0, b.width) * max(0, b.height)
        })
    }
    @discardableResult func tryDockAtEdge(sideOnly:Bool = false) -> Bool {
        guard edgePeekEnabled, let screen = screenForPet(), let edge = EdgeDock.candidate(
            frame: panel.frame, workspace: screen.visibleFrame, screen: screen.frame,
            otherScreens: NSScreen.screens.filter({ $0 !== screen }).map({ $0.frame })) else { return false }
        if sideOnly && edge != .left && edge != .right { return false }
        edgeDock = EdgeDock(edge: edge, frame: panel.frame, workspace: screen.visibleFrame, now: now)
        lookStarted = nil
        _ = updateEdgeDock(at: now, pointer: NSEvent.mouseLocation)
        updateTimer()
        return true
    }
    @discardableResult func updateEdgeDock(at time: TimeInterval, pointer: NSPoint) -> Bool {
        guard var dock = edgeDock else { return false }
        let oldPhase = dock.phase
        let animated = !isPaused && !reduceMotion
        let presentation = dock.update(at: time, pointer: pointer, animated: animated)
        edgeDock = dock
        guard let presentation else {
            panel.setFrameOrigin(dock.expandedFrame.origin)
            clearEdgePresentation()
            playback.play(0, now: time)
            if animated { petView.pose = Pose(row: 0, column: 0) }
            scheduleGesture(); savePosition(); updateTimer()
            return false
        }
        if dock.phase == .popping && oldPhase != .popping && animated { playback.play(4, now: time) }
        let bob = animated && dock.phase == .peeking ? (sin((time - dock.started) * 1.8) * 7).rounded() / 10 : 0
        // Still process hover on every tick, even when no redraw is needed.
        if oldPhase == .peeking && dock.phase == .peeking && petView.headBob == bob { return true }
        if oldPhase != .peeking || dock.phase != .peeking { panel.setFrameOrigin(presentation.origin) }
        petView.headFraction = presentation.headFraction
        petView.peekEdge = dock.edge
        petView.edgeClip = dock.workspace.offsetBy(dx: -presentation.origin.x, dy: -presentation.origin.y)
        petView.headBob = bob
        if animated && dock.phase == .popping { petView.pose = playback.pose(at: time) }
        petView.needsDisplay = true
        return true
    }
    func clearEdgePresentation() {
        edgeDock = nil; petView.headFraction = 0; petView.peekEdge = nil
        petView.edgeClip = nil; petView.headBob = 0; petView.needsDisplay = true
    }
    @objc func bringOutOfHiding() {
        guard let dock = edgeDock else { return }
        panel.setFrameOrigin(dock.expandedFrame.origin)
        clearEdgePresentation(); playback.play(0, now: now)
        if !isPaused && !reduceMotion { petView.pose = Pose(row: 0, column: 0) }
        keepOnScreen(); savePosition(); scheduleGesture(); updateTimer()
    }
    @objc func toggleEdgePeek() {
        defaults.set(!edgePeekEnabled, forKey: "edgePeek")
        if !edgePeekEnabled { bringOutOfHiding() }
    }
    func savePosition() {
        guard !testing else { return }
        let origin = zoom?.base.origin ?? edgeDock?.expandedFrame.origin ?? panel.frame.origin
        defaults.set(homeX ?? origin.x, forKey: "positionX"); defaults.set(origin.y, forKey: "positionY")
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
        stopTrip()
        resetAttention()
        if edgeDock != nil { clearEdgePresentation(); updateTimer() }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: area.maxX - panel.frame.width - 32, y: area.minY + 24)); homeX = panel.frame.minX; savePosition()
    }
    @objc func screenChanged() { returnHome(); keepOnScreen(); homeX = panel.frame.minX; savePosition() }
    @objc func screenSleep() { displaySleeping = true; updateTimer() }
    @objc func screenWake() { displaySleeping = false; if edgeDock == nil { keepOnScreen() }; updateTimer() }
    @objc func motionChanged() {
        stopTrip()
        resetAttention()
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
        let days = Together.days(together,Date())
        let name = item(chinese ? "毛肚 · 相伴第 \(days) 天" : "Maodu · Day \(days)", nil); name.isEnabled = false; menu.addItem(name)
        menu.addItem(item(chinese ? "陪伴设置…" : "Companion Settings…",#selector(showSettings)))
        if quietUntil != nil { menu.addItem(item(chinese ? "结束安静陪伴" : "End Quiet Time",#selector(endQuiet))) }
        menu.addItem(.separator())
        menu.addItem(item(hidden ? "Show Maodu" : "Hide Maodu", #selector(toggleVisibility)))
        menu.addItem(item(isPaused ? "Resume animations" : "Pause animations", #selector(togglePause)))
        menu.addItem(item("Wave hello", #selector(wave)))
        let crazy = item("Go Crazy Now",#selector(goCrazyNow))
        crazy.image = NSImage(systemSymbolName:"bolt.fill",accessibilityDescription:nil)
        menu.addItem(crazy)
        menu.addItem(lifeMenu())
        menu.addItem(secretsMenu())
        menu.addItem(explorerMenu())
        menu.addItem(item("Curiosity · Follow pointer", #selector(toggleCuriosity), checked: curious))
        menu.addItem(item("Occasional playful jumps", #selector(togglePlayful), checked: playful))
        menu.addItem(item("Peekaboo at screen edges", #selector(toggleEdgePeek), checked: edgePeekEnabled))
        if edgeDock != nil { menu.addItem(item("Pop out of hiding", #selector(bringOutOfHiding))) }
        let sizes = item("Size", nil), sizeMenu = NSMenu()
        for (label, value) in PetSize.choices {
            sizeMenu.addItem(item(label, #selector(changeSize(_:)), checked: Int(size) == value, tag: value))
        }
        sizes.submenu = sizeMenu; menu.addItem(sizes)
        menu.addItem(item("Click through Maodu", #selector(toggleClickThrough), checked: clickThrough))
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
    @objc func toggleVisibility() { hidden.toggle(); if hidden { panel.orderOut(nil) } else { bringOutOfHiding(); panel.orderFrontRegardless() }; updateTimer() }
    @objc func togglePause() { isPaused.toggle(); updateTimer() }
    @objc func wave() { play(3) }
    @objc func preview(_ sender: NSMenuItem) { play(sender.tag) }
    @objc func togglePlayful() { defaults.set(!playful, forKey: "playful"); scheduleGesture() }
    @objc func changeSize(_ sender: NSMenuItem) {
        stopTrip()
        bringOutOfHiding()
        defaults.set(sender.tag, forKey: "petWidth")
        objectWillChange.send()
        let old = panel.frame
        panel.setFrame(NSRect(x: old.midX - size / 2, y: old.minY, width: size, height: size * 208 / 192), display: true)
        keepOnScreen(); homeX = panel.frame.minX; savePosition()
    }
    @objc func toggleClickThrough() {
        secrets.reset()
        stopTrip()
        resetAttention()
        clickThrough.toggle()
        if clickThrough { bringOutOfHiding() }
        panel.ignoresMouseEvents = clickThrough || hidden
        status.button?.toolTip = clickThrough ? "Maodu — click here to turn off click-through" : "Maodu — click for settings"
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
        stopTrip()
        resetAttention()
        guard !isPaused, !reduceMotion else { return }
        bringOutOfHiding()
        lookStarted = now
        scheduleGesture()
    }

    func message(_ title: String, _ detail: String) {
        let alert = NSAlert(); alert.messageText = title; alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true); alert.runModal()
    }
    @objc func about() {
        message("Maodu · 毛肚", "Your little silver tabby companion.\nVersion \(version) (Build \(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "dev")) · macOS 13 or later\n\nTry Go Crazy Now for a burst of zoomies or Little Explorer for a walk. Move the pointer nearby and pause for a head tilt. Drag Maodu to see him run. Tap his head or chin. Hold for half a second to pick him up. Right-click him or use the paw in the menu bar for options.\n\n73 original poses and 16 new poses. Runs entirely on your Mac, without ChatGPT, typing, voice, accounts or internet.\n\nThis personal build is ad-hoc signed, not Apple-notarized. Launch at login is optional and off until you enable it.")
    }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { timer?.invalidate(); savePosition() }

    func runSmokeTest() {
        var failures: [String] = []
        func check(_ condition: Bool, _ label: String) { if !condition { failures.append(label) } }
        toggleClickThrough(); tick()
        check(panel.ignoresMouseEvents && clickThrough, "click through stays active")
        togglePause(); check(panel.ignoresMouseEvents, "paused click through")
        togglePause(); toggleClickThrough()
        check(!panel.ignoresMouseEvents && !clickThrough, "click through recovery")
        let options = makeMenu().item(withTitle:"Size")?.submenu?.items ?? []
        check(options.map { $0.title } == ["Small","Regular"],"size choices")
        for option in options {
            changeSize(option)
            check(petView.bounds.width == CGFloat(option.tag) && panel.frame.width == CGFloat(option.tag),"resize")
        }
        let savedCurious = defaults.object(forKey: "curious")
        let savedReduce = reduceMotion
        reduceMotion = false; curious = true
        let nearby = NSPoint(x: panel.frame.maxX + 5, y: panel.frame.minY + panel.frame.height * 0.74)
        let stamp = now
        advance(at: stamp, pointer: nearby)
        check(petView.pose == Pose(row: 9,column: 4), "follow right")
        advance(at: stamp + 0.4, pointer: nearby)
        check(petView.pose.row == 6, "approach paw")
        advance(at: stamp + 2.4, pointer: nearby)
        check(petView.pose.row == 7, "curious tilt")
        toggleCuriosity(); advance(at: stamp + 3, pointer: nearby)
        check(petView.pose.row == 0 && !defaults.bool(forKey: "curious"), "disable and persist")
        toggleCuriosity(); toggleClickThrough(); advance(at: stamp + 4, pointer: nearby)
        check(petView.pose.row == 0, "pass through suppresses curiosity")
        toggleClickThrough()
        if let savedCurious { defaults.set(savedCurious, forKey: "curious") }
        else { defaults.removeObject(forKey: "curious") }
        reduceMotion = savedReduce
        let savedEdgeSetting = defaults.object(forKey: "edgePeek")
        defaults.set(false, forKey: "edgePeek")
        let originalMotion = reduceMotion
        reduceMotion = false
        let originalX = panel.frame.minX
        let far = NSPoint(x:-99999,y:-99999)
        frequency = 0; rest()
        check(nextTrip.isInfinite, "automatic walks off")
        stroll()
        check(trip != nil, "manual walk while automatic walks off")
        advance(at:now+0.8,pointer:far)
        check(panel.frame.minX < originalX && petView.pose.row == 2, "native walk travels left")
        advance(at:now+0.9,pointer:NSPoint(x:panel.frame.midX,y:panel.frame.midY))
        check(trip == nil, "avoid pointer")
        returnHome()
        check(abs(panel.frame.minX-originalX) < 1, "home restored")
        frequency = 2; nextTrip = 0
        advance(at:now,pointer:far)
        check(trip != nil, "automatic walk")
        petView.beginPlacement(at:panel.frame.origin)
        check(trip == nil, "press interrupts outing")
        petView.finishPlacement()
        stroll(); togglePause()
        check(trip == nil && timer == nil, "pause interrupts outing")
        togglePause(); toggleClickThrough(); stroll()
        check(trip == nil, "pass-through blocks walking")
        toggleClickThrough(); reduceMotion = true; stroll()
        check(trip == nil, "reduce motion blocks walking")
        reduceMotion = originalMotion; returnHome()
        check(makeMenu().item(withTitle:"Little Explorer")?.submenu?.items.count == 11, "explorer menu")
        reduceMotion = false
        let launch = panel.frame
        goCrazyNow()
        check(zoom != nil && trail?.ignoresMouseEvents == true && timer!.timeInterval < 0.02, "zoom trail and cadence")
        if let z = zoom {
            advance(at:z.began+0.75,pointer:far)
            check(panel.frame.minX != launch.minX && petView.pose.row == 2,"sprint")
            advance(at:z.began+5,pointer:far)
            check(panel.frame == launch && trail == nil && zoom == nil && timer!.timeInterval > 0.04,"zoom cleanup")
        }
        goCrazyNow(); togglePause()
        check(zoom == nil && trail == nil && timer == nil,"pause cancels zoom")
        togglePause(); reduceMotion = true; goCrazyNow()
        check(zoom == nil,"reduce motion blocks zoom")
        reduceMotion = originalMotion
        check(makeMenu().item(withTitle:"Go Crazy Now") != nil,"crazy menu")
        reduceMotion = false
        let forehead = NSPoint(x:panel.frame.midX,y:panel.frame.maxY-28)
        touchEnabled = true
        petView.beginPlacement(at:forehead); petView.finishPlacement()
        check(moment?.kind == .pat,"forehead")
        petView.beginPlacement(at:forehead); advance(at:now+0.6,pointer:forehead)
        check(moment?.kind == .lift,"pickup")
        petView.movePlacement(to:NSPoint(x:forehead.x-20,y:forehead.y))
        check(touch.lifted && petView.pose.row == 11,"carried")
        petView.finishPlacement()
        check(moment?.kind == .land,"landing")
        touch = Touch(); resetPosition(); reduceMotion = originalMotion
        reduceMotion = false; simulateSecrets = true; secrets = Secrets()
        let baseTime = now
        _ = secretTick(baseTime,far)
        check(secretTick(baseTime+46,far) && moment?.kind.isSecret == true,"auto secret")
        check(secretTick(baseTime+46.1,nearby) && moment?.kind == .innocent,"caught")
        clearMoment(); simulateSecrets = false; reduceMotion = originalMotion
        performHabit(.box,at:now)
        if !reduceMotion {
            advance(at:now+1.6,pointer:far)
            check(petView.pose == Pose(row:11,column:10),"peek box")
            performHabit(.bed,at:now)
            advance(at:now+1,pointer:nearby)
            check(petView.pose == Pose(row:11,column:11),"bed stays on manual preview")
            wakePet(); check(moment == nil && playback.row == 3,"wake")
            play(0)
        }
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
        let systemReduceMotion = reduceMotion
        reduceMotion = false
        petView.beginPlacement(at: NSPoint(x: 100, y: 100))
        petView.movePlacement(to: NSPoint(x: 140, y: 100))
        check(playback.row == 1 && petView.pose.row == 1 && petView.dragging, "drag starts run-right")
        playback.started = now - playback.duration() * 3 - 0.30
        tick()
        check(playback.row == 1 && petView.pose.row == 1 && petView.pose.column > 0, "running loops past a full cycle")
        let runningStarted = playback.started
        petView.movePlacement(to: NSPoint(x: 150, y: 100))
        check(playback.started == runningStarted, "drag samples preserve run phase")
        petView.movePlacement(to: NSPoint(x: 130, y: 100))
        check(playback.started == runningStarted && playback.row == 2 && petView.pose.row == 2, "reversing drag starts run-left")
        petView.movePlacement(to: NSPoint(x: 130, y: 150))
        check(playback.row == 2, "vertical drag retains facing")
        petView.finishPlacement()
        check(!petView.dragging && playback.row == 0 && petView.pose == Pose(row: 0, column: 0), "drag release restores idle")
        for (paused, reduced) in [(true, false), (false, true)] {
            isPaused = paused; reduceMotion = reduced; updateTimer()
            let stillPose = petView.pose
            let initialPosition = panel.frame.origin
            petView.beginPlacement(at: NSPoint(x: 100, y: 100))
            petView.movePlacement(to: NSPoint(x: 80, y: 100))
            check(petView.pose == stillPose && panel.frame.minX == initialPosition.x - 20, "frozen animation still permits placement")
            petView.finishPlacement()
        }
        isPaused = false; reduceMotion = false; updateTimer()
        petView.beginPlacement(at: NSPoint(x: 100, y: 100))
        petView.movePlacement(to: NSPoint(x: 101, y: 101))
        petView.finishPlacement()
        check(playback.row == 3, "click without dragging still waves")
        reduceMotion = systemReduceMotion
        resetPosition(); play(0)
        if let screen = screenForPet() {
            defaults.set(true, forKey: "edgePeek")
            let area = screen.visibleFrame
            let originalReduceMotion = reduceMotion
            reduceMotion = false
            panel.setFrameOrigin(NSPoint(x: area.minX, y: area.midY - panel.frame.height / 2))
            // Inject the already-tested edge decision to make this integration check
            // independent of a particular multi-monitor desk arrangement.
            let start = now
            edgeDock = EdgeDock(edge: .left, frame: panel.frame, workspace: area, now: start)
            let hot = NSPoint(x: edgeDock!.hoverRegion.midX, y: edgeDock!.hoverRegion.midY)
            let away = NSPoint(x: area.midX, y: area.midY)
            _ = updateEdgeDock(at: start + 0.4, pointer: hot)
            check(edgeDock?.phase == .peeking && petView.headFraction == 1, "edge tuck uses peeking artwork")
            check(panel.frame.minX < area.minX && petView.edgeClip != nil, "edge tuck is partially offscreen and clipped")
            _ = updateEdgeDock(at: start + 0.5, pointer: away)
            _ = updateEdgeDock(at: start + 0.6, pointer: hot)
            check(edgeDock?.phase == .popping && playback.row == 4, "hover selects pop-out jump")
            _ = updateEdgeDock(at: start + 1.4, pointer: hot)
            check(edgeDock == nil && petView.headFraction == 0 && area.contains(panel.frame), "hop returns full companion to workspace")
            isPaused = true
            edgeDock = EdgeDock(edge: .left, frame: panel.frame, workspace: area, now: now)
            _ = updateEdgeDock(at: now, pointer: away)
            updateTimer()
            check(timer != nil && edgeDock?.phase == .peeking, "paused peeking still polls hover")
            bringOutOfHiding()
            check(edgeDock == nil && timer == nil, "manual recovery clears peek and preserves pause")
            isPaused = false; reduceMotion = originalReduceMotion; updateTimer(); resetPosition()
        }
        if let savedEdgeSetting { defaults.set(savedEdgeSetting, forKey: "edgePeek") }
        else { defaults.removeObject(forKey: "edgePeek") }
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
            setNature(.mellow)
            check(defaults.integer(forKey:"nature")==0,"mellow persists")
            setNature(.classic)
            setQuiet(25)
            nextGesture = 0; nextTrip = 0
            advance(at:now,pointer:NSPoint(x:-9999,y:-9999))
            check(trip == nil && moment == nil && playback.row == 0,"quiet suppresses play")
            expireQuiet(Date().addingTimeInterval(1600))
            check(quietUntil == nil && nextGesture > now,"quiet expires without burst")
            let prior = together
            finishFirstMet(Together.birthday,confirmed:false)
            check(together == prior,"cancel date edit")
            finishFirstMet(Together.birthday,confirmed:true)
            check(together == Together.birthday && defaults.object(forKey:"together") as? Date == together,"save date")
            finishFirstMet(prior,confirmed:true)
            let testView = settingsView()
            check(testView.fittingSize.width == 420,"settings layout")
            if let path = Bundle.main.object(forInfoDictionaryKey:"MaoduSmokeReport") as? String {
                captureSettings(at:URL(fileURLWithPath:path).deletingLastPathComponent())
            }
            let output: [String: Any] = ["passed": failures.isEmpty, "failures": failures, "version": version, "posesLoaded": Artwork.counts.reduce(0,+)+16, "platform": ProcessInfo.processInfo.operatingSystemVersionString, "test": "personality, quiet time, settings, native AppKit secret play, box, bed, touch, pickup, landing, zoomies, walking, interruption, home, curiosity, playback, window, drag, edge tuck/hover/pop-out integration, hit-testing and timer smoke test", "notTested": ["physical mouse dragging and hover", "login registration", "Intel runtime", "other macOS releases", "notarization"]]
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

#if !MAODU_LOGIC_TEST
@main enum MaoduApplication {
    static func main() {
        let app = NSApplication.shared
        let companion = Companion()
        app.delegate = companion
        withExtendedLifetime(companion) { app.run() }
    }
}
#endif
