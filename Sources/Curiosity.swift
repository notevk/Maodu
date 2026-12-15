import AppKit

// Driven by the existing animation clock. No event tap or cursor history.
struct Curiosity {
    private var anchor: NSPoint?
    private var stillSince = 0.0
    private var facing: Int?
    private var lastTurn = 0.0
    private var pawStart: Double?
    private var greeted = false
    private var tilted = false
    private var lastPose: Pose?
    private var leftAt: Double?
    private var cachedPoint: NSPoint?
    private var cachedFrame = NSRect.zero
    private var resting = false

    mutating func update(at t: Double, pointer p: NSPoint, frame f: NSRect) -> Pose? {
        if resting && cachedPoint == p && cachedFrame == f { return nil }
        cachedPoint = p; cachedFrame = f; resting = false
        let x = p.x - f.midX, y = p.y - (f.minY + f.height * 0.74)
        let distance = hypot(x,y) / f.width
        if distance > (anchor == nil ? 2.3 : 2.55) {
            if anchor == nil { resting = true; return nil }
            if leftAt == nil { leftAt = t }
            if t - leftAt! < 0.22 { return lastPose }
            self = Curiosity()
            return nil
        }
        leftAt = nil
        if anchor == nil || hypot(p.x - anchor!.x, p.y - anchor!.y) > 6 {
            anchor = p; stillSince = t
        }
        let still = t - stillSince
        // Clockwise, starting at twelve o'clock. Ignore tiny moves near the nose.
        if distance >= 0.10 {
            let sector = atan2(x,y) * 8 / CGFloat.pi
            let delta = abs(sector - CGFloat(facing ?? 0))
            if facing == nil || (min(delta,16-delta) > 0.64 && t - lastTurn >= 0.085) {
                facing = (Int(sector.rounded()) + 16) % 16
                lastTurn = t
            }
        }
        let direction = facing ?? 0
        var pose: Pose? = Pose(row: 9 + direction / 8, column: direction % 8)
        if distance > 1.25 { pawStart = nil }
        if !greeted && distance < 0.95 && still >= 0.25 && still < 0.6 {
            greeted = true; pawStart = t
        }
        if let start = pawStart, t - start < Playback.durations[6].reduce(0,+) {
            pose = Playback(row: 6, started: start).pose(at: t)
        } else if still >= 2.0 && still < 2.0 + Playback.durations[7].reduce(0,+) && !tilted {
            pose = Playback(row: 7, started: stillSince + 2).pose(at: t)
        } else if still >= 3.5 {
            tilted = true; resting = true; pose = nil
        }
        lastPose = pose
        return pose
    }
}
