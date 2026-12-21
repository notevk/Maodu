import AppKit

struct Outing {
    let start, end: CGFloat
    let began, pause, speed: Double
    let dash: Bool
    let hide: Bool
    var travel: Double { abs(end-start)/speed }
    var duration: Double { travel + pause + 0.45 }
    struct Sample { let x: CGFloat; let pose: Pose }

    static func plan(frame: NSRect, area: NSRect, home: CGFloat, radius: Int,
                     right: Bool, length: CGFloat, dash: Bool, pause: Double,
                     peek: Bool, now: Double) -> Outing? {
        let w = frame.width
        guard area.width >= w, frame.minY >= area.minY-1, frame.maxY <= area.maxY+1 else { return nil }
        let reach = radius == 0 ? area.width : CGFloat(radius)*w
        let low = max(area.minX,home-reach), high = min(area.maxX-w,home+reach)
        let x = frame.minX
        guard x >= low-1 && x <= high+1 else { return nil }
        let goRight = right ? high-x >= w*0.5 : x-low < w*0.5
        let limit = goRight ? high : low
        guard abs(limit-x) >= w*0.48 else { return nil }
        let edge = limit == area.minX || limit == area.maxX-w
        let hide = peek && edge && abs(limit-x) <= 4*w
        let distance = min(abs(limit-x), length*w)
        let target = hide ? limit : x + (goRight ? distance : -distance)
        return Outing(start:x,end:target,began:now,pause:pause,speed:w*(dash ? 1.42 : 0.64),dash:dash,hide:hide)
    }

    func sample(_ time: Double) -> Sample? {
        let t = max(0,time-began)
        guard t < duration else { return nil }
        let right = end > start
        let look = Pose(row:right ? 9 : 10,column:4)
        let half = travel/2
        if t < 0.45 { return Sample(x:start,pose:look) }
        let u = t-0.45
        if u >= half && u < half+pause {
            let turn = u-half > pause*0.55
            return Sample(x:(start+end)/2,pose:turn ? Pose(row:right ? 10 : 9,column:4) : look)
        }
        let moving = u < half ? u : u-pause
        let pose = Playback(row:right ? 1 : 2,started:0).pose(at:moving*(dash ? 1.18 : 0.68),looping:true)
        return Sample(x:start+(end-start)*moving/travel,pose:pose)
    }
}

extension Companion {
    func rest() {
        let interval: ClosedRange<Double>
        switch frequency {
        case 1: interval = 180...300
        case 2: interval = 60...120
        case 3: interval = 20...40
        default: nextTrip = .infinity; return
        }
        nextTrip = now + Double.random(in:interval)*routine.delay*nature.pace
    }
    func stopTrip() {
        clearMoment()
        finishZoom()
        if trip != nil {
            trip = nil
            petView.pose = Pose(row:0,column:0)
            playback.play(0,now:now)
            scheduleGesture()
        }
        rest()
    }
    func startTrip(_ time:Double, manual:Bool) {
        guard !hidden, !isPaused, !reduceMotion, !displaySleeping, !clickThrough,
              petView.mouseStart == nil, edgeDock == nil, let area = screenForPet()?.visibleFrame else { return }
        rest()
        let frame = panel.frame
        if homeX == nil { homeX = frame.minX }
        let dash = !manual && Int.random(in:0..<5) == 0
        guard let route = Outing.plan(frame:frame,area:area,home:homeX!,radius:radius,
            right:Bool.random(),length:CGFloat.random(in:1.1...2.6),dash:dash,
            pause:manual || (!dash && Bool.random()) ? Double.random(in:0.85...1.55) : 0,
            peek:edgePeekEnabled && Int.random(in:0..<4) == 0,now:time) else { return }
        trip = route
        curiosity = Curiosity(); lookStarted = nil
        playback.play(0,now:time)
    }
    func walk(at time:Double, pointer:NSPoint) -> Bool {
        if trip == nil {
            guard quietUntil == nil, time >= nextTrip, playback.row == 0, !clickThrough, petView.mouseStart == nil,
                  !panel.frame.insetBy(dx:-panel.frame.width*2.5,dy:-panel.frame.width*2.5).contains(pointer) else { return false }
            startTrip(time,manual:false)
        }
        guard let route = trip else { return false }
        let sample = route.sample(time)
        let x = sample?.x ?? route.end
        let swept = panel.frame.union(NSRect(origin:NSPoint(x:x,y:panel.frame.minY),size:panel.frame.size))
        if swept.insetBy(dx:-12,dy:-12).contains(pointer) {
            stopTrip()
            return false
        }
        if abs(panel.frame.minX-x) >= 0.5 { panel.setFrameOrigin(NSPoint(x:x,y:panel.frame.minY)) }
        if let sample { petView.pose = sample.pose; return true }
        stopTrip()
        if route.hide && tryDockAtEdge(sideOnly:true) { edgeDock?.autoReturn = true }
        return true
    }
    @objc func stroll() {
        bringOutOfHiding()
        stopTrip()
        startTrip(now,manual:true)
    }
    @objc func setFrequency(_ sender:NSMenuItem) {
        frequency = sender.tag; defaults.set(frequency,forKey:"tripFrequency")
        stopTrip()
        if edgeDock?.autoReturn == true { bringOutOfHiding() }
    }
    @objc func setRadius(_ sender:NSMenuItem) {
        stopTrip(); bringOutOfHiding()
        radius = sender.tag; defaults.set(radius,forKey:"tripRadius")
        homeX = panel.frame.minX; savePosition()
    }
    @objc func returnHome() {
        stopTrip(); bringOutOfHiding()
        if let homeX { panel.setFrameOrigin(NSPoint(x:homeX,y:panel.frame.minY)); keepOnScreen() }
    }
    func explorerMenu() -> NSMenuItem {
        let root = item("Little Explorer",nil), menu = NSMenu()
        menu.autoenablesItems = false
        let go = item("Walk now",#selector(stroll))
        go.isEnabled = !hidden && !isPaused && !reduceMotion && !clickThrough
        menu.addItem(go)
        menu.addItem(item("Return home",#selector(returnHome)))
        menu.addItem(.separator())
        for (i,title) in ["Off","Quiet · 3–5 min","Natural · 1–2 min","Active · 20–40 sec"].enumerated() {
            menu.addItem(item(title,#selector(setFrequency(_:)),checked:frequency == i,tag:i))
        }
        menu.addItem(.separator())
        for (i,title) in [(1,"Nearby · 1 body length"),(3,"Nearby · 3 body lengths"),(0,"Current screen")] {
            menu.addItem(item(title,#selector(setRadius(_:)),checked:radius == i,tag:i))
        }
        root.submenu = menu
        return root
    }
}
