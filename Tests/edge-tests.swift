import AppKit

func checkEdges(_ check: (Bool, String) -> Void) {
    let screen = NSRect(x: 0, y: 0, width: 1200, height: 800)
    let workspace = NSRect(x: 0, y: 40, width: 1200, height: 735)
    let size = NSSize(width: 160, height: 173)
    let frames: [ScreenEdge: NSRect] = [
        .left: NSRect(origin: NSPoint(x: 0, y: 200), size: size),
        .right: NSRect(origin: NSPoint(x: 1040, y: 200), size: size),
        .bottom: NSRect(origin: NSPoint(x: 400, y: 40), size: size),
        .top: NSRect(origin: NSPoint(x: 400, y: 602), size: size)
    ]
    check(EdgeDock.candidate(frame: NSRect(x: 400, y: 300, width: 160, height: 173), workspace: workspace, screen: screen, otherScreens: []) == nil, "middle of desktop never docks")
    let outside = NSPoint(x: 600, y: 400)
    for edge in ScreenEdge.allCases {
        let frame = frames[edge]!
        check(EdgeDock.candidate(frame: frame, workspace: workspace, screen: screen, otherScreens: []) == edge, "detect \(edge.rawValue) edge")
        var dock = EdgeDock(edge: edge, frame: frame, workspace: workspace, now: 100)
        let hot = NSPoint(x: dock.hoverRegion.midX, y: dock.hoverRegion.midY)
        check(workspace.contains(dock.hoverRegion), "hover region remains in workspace \(edge)")
        check(workspace.contains(dock.expandedFrame), "pop-out finishes on screen \(edge)")
        let start = dock.update(at: 100, pointer: hot, animated: true)!
        check(start.origin == frame.origin && start.headFraction == 0, "tuck begins continuously \(edge)")
        let tucked = dock.update(at: 100.5, pointer: hot, animated: true)!
        check(dock.phase == .peeking && !dock.hoverArmed && tucked.headFraction == 1, "drop does not immediately trigger pop \(edge)")
        _ = dock.update(at: 101, pointer: hot, animated: true)
        check(dock.phase == .peeking, "hover must leave before reentering \(edge)")
        _ = dock.update(at: 101.1, pointer: outside, animated: true)
        check(dock.hoverArmed, "leaving arms the hover \(edge)")
        _ = dock.update(at: 101.2, pointer: hot, animated: true)
        check(dock.phase == .popping, "hover entry triggers pop \(edge)")
        let jump = dock.update(at: 101.4, pointer: outside, animated: true)!
        check(jump.origin.y >= min(dock.tuckedFrame.minY, dock.expandedFrame.minY), "hop has upward arc \(edge)")
        check(dock.update(at: 102, pointer: hot, animated: true) == nil, "pop completes \(edge)")
        var reduced = EdgeDock(edge: edge, frame: frame, workspace: workspace, now: 0)
        _ = reduced.update(at: 0, pointer: outside, animated: false)
        check(reduced.phase == .peeking, "Reduce Motion tucks without animation \(edge)")
        check(reduced.update(at: 0.1, pointer: hot, animated: false) == nil, "Reduce Motion reveals immediately \(edge)")
        var clock = EdgeDock(edge: edge, frame: frame, workspace: workspace, now: 0)
        clock.shiftClock(by: 50)
        _ = clock.update(at: 50.1, pointer: outside, animated: true)
        check(clock.phase == .tucking, "sleep preserves transition time \(edge)")
    }
    let neighbours: [(ScreenEdge, NSRect)] = [
        (.left, NSRect(x: -1200, y: 0, width: 1200, height: 800)),
        (.right, NSRect(x: 1200, y: 0, width: 1200, height: 800)),
        (.bottom, NSRect(x: 0, y: -800, width: 1200, height: 800)),
        (.top, NSRect(x: 0, y: 800, width: 1200, height: 800))
    ]
    for (edge, neighbour) in neighbours {
        check(EdgeDock.candidate(frame: frames[edge]!, workspace: workspace, screen: screen, otherScreens: [neighbour]) == nil, "shared monitor boundary does not dock \(edge)")
    }
    let negative = NSRect(x: -1500, y: -100, width: 1200, height: 800)
    let frame = NSRect(x: -1500, y: 100, width: 240, height: 260)
    let dock = EdgeDock(edge: .left, frame: frame, workspace: negative, now: 0)
    check(negative.contains(dock.expandedFrame), "negative-coordinate monitor supports large pet")
    check(abs(dock.tuckedFrame.intersection(negative).width - 91.2) < 0.01, "peek scales with pet size")
}

func renderEdgeChecks(resources: URL, output: URL) throws {
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let artwork = try Artwork(url: resources.appendingPathComponent("maodu-spritesheet.png"))
    guard let peek = NSImage(contentsOf: resources.appendingPathComponent("maodu-peek.png")) else { throw NSError(domain: "Test", code: 1) }
    let area = NSRect(x: 0, y: 0, width: 640, height: 400)
    let size = NSSize(width: 160, height: 160 * 208 / 192)
    func render(name: String, origin: NSPoint, edge: ScreenEdge?, fraction: CGFloat, pose: Pose, clipped: Bool) throws {
        let context = CGContext(data: nil, width: 1280, height: 800, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.scaleBy(x: 2, y: 2)
        context.setFillColor(CGColor(red: 0.10, green: 0.15, blue: 0.22, alpha: 1))
        context.fill(area)
        context.translateBy(x: origin.x, y: origin.y)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        PetRenderer.draw(artwork: artwork, pose: pose, peek: peek, headFraction: fraction, edge: edge,
                         clip: clipped ? area.offsetBy(dx: -origin.x, dy: -origin.y) : nil,
                         bounds: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name + ".png"))
    }
    for edge in ScreenEdge.allCases {
        let frame: NSRect
        switch edge {
        case .left: frame = NSRect(origin: NSPoint(x: 0, y: 100), size: size)
        case .right: frame = NSRect(origin: NSPoint(x: area.maxX - size.width, y: 100), size: size)
        case .bottom: frame = NSRect(origin: NSPoint(x: 240, y: 0), size: size)
        case .top: frame = NSRect(origin: NSPoint(x: 240, y: area.maxY - size.height), size: size)
        }
        var dock = EdgeDock(edge: edge, frame: frame, workspace: area, now: 0)
        let hidden = dock.update(at: 0.5, pointer: NSPoint(x: 400, y: 200), animated: true)!
        try render(name: "peek-\(edge.rawValue)", origin: hidden.origin, edge: edge, fraction: 1, pose: Pose(row: 0, column: 0), clipped: true)
    }
    var dock = EdgeDock(edge: .left, frame: NSRect(origin: NSPoint(x: 0, y: 100), size: size), workspace: area, now: 0)
    let away = NSPoint(x: 500, y: 200)
    for index in 0..<50 {
        let time = Double(index) * 0.05
        let hot = NSPoint(x: dock.hoverRegion.midX, y: dock.hoverRegion.midY)
        let pointer = time >= 1 ? hot : away
        let sample = dock.update(at: time, pointer: pointer, animated: true)
        let origin = sample?.origin ?? dock.expandedFrame.origin
        var playback = Playback(); playback.play(4, now: 1)
        let pose = dock.phase == .popping && sample != nil ? playback.pose(at: time) : Pose(row: 0, column: 0)
        try render(name: String(format: "sequence-%03d", index), origin: origin, edge: sample == nil ? nil : .left,
                   fraction: sample?.headFraction ?? 0, pose: pose, clipped: sample != nil)
    }
}
