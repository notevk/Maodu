import AppKit

// Positions in screen coordinates. Every burst ends where it started.
struct Zoomies {
    struct Frame {
        let rect: NSRect
        let pose: Pose
        let running: Bool
    }
    let began: Double
    let base: NSRect
    let stage: NSRect
    let stops: [CGFloat]
    let times = [0.46,0.98,1.38,1.75,2.02,2.36,2.83,3.21,3.58,3.98]
    let duration = 4.85

    init?(base: NSRect, area: NSRect, home: CGFloat, radius: Int, now: Double) {
        let w = base.width
        let span = radius == 0 ? area.width : w * CGFloat(radius)
        let left = max(area.minX, home-span, base.minX-5*w)
        let right = min(area.maxX-w, home+span, base.minX+5*w)
        guard right-left >= w*0.45, base.minX >= left-1, base.minX <= right+1 else { return nil }
        self.base = base; began = now
        let high = min(area.maxY,base.maxY+w*0.87)
        stage = NSRect(x:left,y:base.minY,width:right-left+w,height:max(base.height,high-base.minY))
        let a = base.minX-left > right-base.minX ? left : right
        let b = left+right-a
        let x = base.minX
        stops = [x,a,b,a+(b-a)*0.19,b+(a-b)*0.21,a,b,a,(abs(x-b) < w*0.4 ? b+(a-b)*0.48 : b),x]
    }

    func frame(_ time: Double) -> Frame {
        let t = time-began
        if t < times[0] {
            let facingRight = stops[1] > stops[0]
            return Frame(rect:base,pose:Pose(row:(t < 0.18) == facingRight ? 10:9,column:4),running:false)
        }
        for i in 1..<times.count where t < times[i] {
            let u = (t-times[i-1])/(times[i]-times[i-1])
            let dx = stops[i]-stops[i-1]
            let lift = [2,5,7,9].contains(i) ? min(stage.height-base.height, base.width*(i == 5 ? 0.85:0.57)) : 0
            let y = lift*4*u*(1-u)
            let x = stops[i-1]+dx*u
            let pose = Playback(row:dx > 0 ? 1:2,started:0).pose(at:t*2.55,looping:true)
            return Frame(rect:base.offsetBy(dx:x-base.minX,dy:y),pose:pose,running:true)
        }
        return Frame(rect:base,pose:Playback(row:0,started:0.72).pose(at:t),running:false)
    }

    // Temporal motion blur: integrate earlier silhouettes along the exact arc,
    // including turns. Keep the current cat crisp on a separate interactive layer.
    func drawTrail(at time: Double, artwork: Artwork, origin: NSPoint) {
        guard time-began >= times[0], time-began < times.last!+0.23 else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current?.imageInterpolation = .medium
        for j in (1...36).reversed() {
            let age = CGFloat(j)/36
            let old = frame(time-age*0.22)
            if !old.running { continue }
            let rect = old.rect.offsetBy(dx:-origin.x,dy:-origin.y)
            let echo: CGFloat = [10,21,32].contains(j) ? 0.17 : 0
            artwork.ghost(old.pose).draw(in:rect,from:.zero,operation:.sourceOver,
                fraction:(0.094+echo)*(1-age*0.91))
        }
    }
}

final class TrailView: NSView {
    var burst: Zoomies!
    var artwork: Artwork!
    var time: Double = 0
    override var isOpaque: Bool { false }
    override func draw(_ rect: NSRect) {
        NSColor.clear.setFill(); rect.fill(using:.copy)
        burst.drawTrail(at:time,artwork:artwork,origin:burst.stage.origin)
    }
}

extension Companion {
    @objc func goCrazyNow() {
        guard !hidden, !isPaused, !reduceMotion, !displaySleeping, petView.mouseStart == nil else { return }
        bringOutOfHiding(); stopTrip()
        guard let area = screenForPet()?.visibleFrame,
              let burst = Zoomies(base:panel.frame,area:area,home:homeX ?? panel.frame.minX,radius:radius,now:now) else { return }
        curiosity = Curiosity(); lookStarted = nil
        playback.play(0,now:now)
        let ghost = PetPanel(contentRect:burst.stage,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        ghost.isOpaque = false; ghost.backgroundColor = .clear; ghost.hasShadow = false
        ghost.ignoresMouseEvents = true; ghost.hidesOnDeactivate = false
        ghost.animationBehavior = .none; ghost.isReleasedWhenClosed = false
        ghost.level = panel.level; ghost.collectionBehavior = panel.collectionBehavior
        let view = TrailView(frame:NSRect(origin:.zero,size:burst.stage.size))
        view.burst = burst; view.artwork = artwork; view.time = burst.began
        ghost.contentView = view
        ghost.order(.below,relativeTo:panel.windowNumber)
        trail = ghost; zoom = burst
        timer?.invalidate(); timer = nil; updateTimer()
    }
    func finishZoom(restore: Bool = true) {
        guard let burst = zoom else { return }
        zoom = nil; trail?.orderOut(nil); trail = nil
        if restore { panel.setFrameOrigin(burst.base.origin) }
        playback.play(0,now:now); petView.pose = Pose(row:0,column:0)
        timer?.invalidate(); timer = nil
        scheduleGesture(); rest()
        if !hidden && !isPaused && !displaySleeping { updateTimer() }
    }
    func animateZoom(_ time: Double) {
        guard let burst = zoom else { return }
        if time-burst.began >= burst.duration { finishZoom(); return }
        let frame = burst.frame(time)
        panel.setFrameOrigin(frame.rect.origin)
        petView.pose = frame.pose
        if let view = trail?.contentView as? TrailView {
            view.time = time; view.needsDisplay = true
        }
    }
}
