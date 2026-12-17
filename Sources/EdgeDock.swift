import AppKit

enum ScreenEdge: String, CaseIterable {
    case left, right, bottom, top
}

// Pure geometry/state logic: no cursor monitoring, window calls or saved preferences.
struct EdgeDock {
    enum Phase { case tucking, peeking, popping }
    struct Presentation {
        let origin: NSPoint
        let headFraction: CGFloat
    }
    static let tuckDuration = 0.34
    static let popDuration = 0.64
    var autoReturn = false
    let edge: ScreenEdge
    let workspace: NSRect
    let size: NSSize
    let expandedFrame: NSRect
    let tuckedFrame: NSRect
    private let from: NSPoint
    private(set) var phase: Phase = .tucking
    private(set) var started: TimeInterval
    private(set) var hoverArmed = false

    init(edge: ScreenEdge, frame: NSRect, workspace: NSRect, now: TimeInterval) {
        self.edge = edge; self.workspace = workspace; size = frame.size
        from = frame.origin; started = now
        var expanded = Self.clamped(frame, to: workspace)
        let inset: CGFloat = 14
        let visibleWidth = max(32, frame.width * 0.38)
        let visibleHeight = max(40, frame.height * 0.62)
        var tucked = expanded
        switch edge {
        case .left:
            expanded.origin.x = workspace.minX + inset
            tucked.origin.x = workspace.minX - (frame.width - visibleWidth)
        case .right:
            expanded.origin.x = workspace.maxX - frame.width - inset
            tucked.origin.x = workspace.maxX - visibleWidth
        case .bottom:
            expanded.origin.y = workspace.minY + inset
            tucked.origin.y = workspace.minY - (frame.height - visibleHeight)
        case .top:
            expanded.origin.y = workspace.maxY - frame.height - inset
            tucked.origin.y = workspace.maxY - visibleHeight
        }
        expandedFrame = Self.clamped(expanded, to: workspace)
        tuckedFrame = tucked
    }

    var hoverRegion: NSRect {
        tuckedFrame.intersection(workspace).insetBy(dx: -8, dy: -8).intersection(workspace)
    }

    static func clamped(_ frame: NSRect, to area: NSRect) -> NSRect {
        var result = frame
        result.origin.x = min(max(frame.minX, area.minX), max(area.minX, area.maxX - frame.width))
        result.origin.y = min(max(frame.minY, area.minY), max(area.minY, area.maxY - frame.height))
        return result
    }

    static func candidate(frame: NSRect, workspace: NSRect, screen: NSRect, otherScreens: [NSRect]) -> ScreenEdge? {
        let distances: [(ScreenEdge, CGFloat)] = [
            (.left, max(0, frame.minX - workspace.minX)),
            (.right, max(0, workspace.maxX - frame.maxX)),
            (.bottom, max(0, frame.minY - workspace.minY)),
            (.top, max(0, workspace.maxY - frame.maxY))
        ]
        // Probe across the physical display boundary, not across Dock/menu-bar insets.
        let probes: [ScreenEdge: NSPoint] = [
            .left: NSPoint(x: screen.minX - 2, y: frame.midY),
            .right: NSPoint(x: screen.maxX + 2, y: frame.midY),
            .bottom: NSPoint(x: frame.midX, y: screen.minY - 2),
            .top: NSPoint(x: frame.midX, y: screen.maxY + 2)
        ]
        return distances.enumerated().filter { _, pair in
            pair.1 <= 24 && !otherScreens.contains(where: { $0.contains(probes[pair.0]!) })
        }.min { a, b in a.element.1 == b.element.1 ? a.offset < b.offset : a.element.1 < b.element.1 }?.element.0
    }

    mutating func shiftClock(by elapsed: TimeInterval) { started += elapsed }

    // nil means the hop has completed; the controller restores expandedFrame.
    mutating func update(at now: TimeInterval, pointer: NSPoint, animated: Bool) -> Presentation? {
        if phase == .tucking && (!animated || now - started >= Self.tuckDuration) {
            phase = .peeking; started = now
        }
        if phase == .peeking {
            if autoReturn && now - started >= 4 { phase = .popping; started = now }
            else if !hoverRegion.contains(pointer) { hoverArmed = true }
            else if hoverArmed { phase = .popping; started = now }
        }
        if phase == .popping && (!animated || now - started >= Self.popDuration) { return nil }
        switch phase {
        case .tucking:
            let t = min(1, max(0, (now - started) / Self.tuckDuration))
            let eased = t * t * (3 - 2 * t)
            return Presentation(origin: Self.mix(from, tuckedFrame.origin, eased), headFraction: eased)
        case .peeking:
            return Presentation(origin: tuckedFrame.origin, headFraction: 1)
        case .popping:
            let t = min(1, max(0, (now - started) / Self.popDuration))
            let eased = 1 - pow(1 - t, 3)
            var point = Self.mix(tuckedFrame.origin, expandedFrame.origin, eased)
            // Lift along a small arc while sliding into view. Rendering is clipped to
            // this workspace so the pose never spills onto an adjoining display.
            point.y += sin(t * .pi) * min(30, size.height * 0.16)
            return Presentation(origin: point, headFraction: max(0, 1 - CGFloat(t) / 0.65))
        }
    }
    private static func mix(_ from: NSPoint, _ to: NSPoint, _ t: Double) -> NSPoint {
        NSPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
    }
}

// Used by the actual NSView and by the native offscreen render checks.
enum PetRenderer {
    // Fractional time, lean, rise, and stretch. Anchor near the floor so
    // the reclining back and the dancer's supporting foot stay grounded.
    static func gesture(_ kind:Habit, _ phase:CGFloat) -> (degrees:CGFloat,rise:CGFloat,stretch:CGFloat) {
        typealias Key = (CGFloat,CGFloat,CGFloat,CGFloat)
        let keys:[Key] = kind == .roll ? [
            (0,0,0,1), (0.19,-3,0,1.025), (0.33,-2.8,0,1.012),
            (0.56,2.1,0,1.045), (0.74,0.6,0,1), (0.87,-1,0,1.014), (1,0,0,1)
        ] : [
            (0,0,0,1), (0.08,-4,0,0.96), (0.17,5,0.042,1),
            (0.25,3,0,0.96), (0.35,-5,0.025,1), (0.44,-3,0,0.98),
            (0.53,4,0,1), (0.62,-4,0,0.96), (0.71,4,0.046,1),
            (0.79,2,0,0.96), (0.89,-3,0,1), (1,0,0,1)
        ]
        let i = keys.firstIndex { $0.0 > phase } ?? keys.count-1
        let a = keys[max(1,i)-1], b = keys[max(1,i)]
        let t = max(0,min(1,(phase-a.0)/(b.0-a.0)))
        let u = t*t*(3-2*t)
        let angle = (a.1+(b.1-a.1)*u)
        let rise = a.2+(b.2-a.2)*u
        let stretch = a.3+(b.3-a.3)*u
        return (angle,rise,stretch)
    }

    static func draw(artwork: Artwork, pose: Pose, peek: NSImage?, headFraction: CGFloat,
                     edge: ScreenEdge?, clip: NSRect?, bounds: NSRect, bob: CGFloat = 0, habit:Habit? = nil, motion:Float = 0) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        if let clip { NSBezierPath(rect: clip.intersection(bounds)).addClip() }
        NSGraphicsContext.current?.imageInterpolation = .high
        if pose.row == 11 {
            let m = CGFloat(motion)
            let tr = NSAffineTransform()
            tr.translateX(by:bounds.midX,yBy:bounds.midY)
            switch habit {
            case .nap,.bed:
                tr.translateX(by:0,yBy:bounds.height*0.005*m)
                tr.scaleX(by:1+0.006*m,yBy:1+0.019*m)
            case .dizzy: tr.rotate(byDegrees:17*m)
            case .lift: tr.rotate(byDegrees:4*m)
            case .dance,.roll:
                let g = gesture(habit ?? .roll,m)
                let pivot = bounds.height * (habit == .roll ? 0.34 : 0.43)
                tr.translateX(by:0,yBy:bounds.height*g.rise-pivot)
                tr.rotate(byDegrees:g.degrees)
                tr.scaleX(by:1,yBy:g.stretch)
                tr.translateX(by:0,yBy:pivot)
            case .tail:
                tr.scaleX(by:m < 0 ? -1:1,yBy:1)
                tr.rotate(byDegrees:6*m)
            default: tr.rotate(byDegrees:3*m)
            }
            tr.translateX(by:-bounds.midX,yBy:-bounds.midY); tr.concat()
        }
        if headFraction < 1 {
            artwork.displayImage(pose,width:bounds.width).draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1 - headFraction)
        }
        if let peek, headFraction > 0 {
            NSGraphicsContext.saveGraphicsState()
            if edge == .top {
                let flip = NSAffineTransform()
                flip.translateX(by: bounds.midX, yBy: bounds.midY)
                flip.rotate(byDegrees: 180)
                flip.translateX(by: -bounds.midX, yBy: -bounds.midY)
                flip.concat()
            }
            // Fit the square head without distorting its proportions.
            let length = min(bounds.width, bounds.height)
            let head = NSRect(x: bounds.midX - length / 2, y: bounds.midY - length / 2 + bob, width: length, height: length)
            peek.draw(in: head, from: .zero, operation: .sourceOver, fraction: headFraction)
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
