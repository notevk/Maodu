import AppKit

// Pixel registration on the 1.6.3 atlas. Independent baselines avoid
// clipping the lifted tail and the tips of the ears during the dance.
enum LifeAtlas {
    static let top = [0,310,625,928,1254]
    static let floorY = [304,304,306,306,594,612,614,610,911,911,911,911,1230,1233,1236,1240]
    static let centerX = [169,486,786,1085,159,480,785,1118,154,468,782,1097,154,468,759,1107]
    static let widths = [300,300,319,319,309,302,312,300,300,300,300,319,296,333,321,294]
    static func load(_ url:URL) throws -> [CGImage] {
        guard let rep = NSBitmapImageRep(data:try Data(contentsOf:url)),
              rep.pixelsWide == 1254, rep.pixelsHigh == 1254, rep.samplesPerPixel == 4,
              rep.bitsPerSample == 8, rep.bitmapFormat.contains(.alphaNonpremultiplied),
              let p = rep.bitmapData else { throw NSError(domain:"Maodu",code:8) }
        // Preserve the original illustration palette. Drop only faint matte noise.
        for y in 0..<1254 {
            for x in 0..<1254 {
                let a = y*rep.bytesPerRow+x*4+3
                if p[a] < 16 { p[a] = 0 }
            }
        }
        // All three poses use a single carton. Only the cat inside the
        // aperture changes. Anchor the rim, sides, seeds and logo to frame 8.
        for dx in [314,628] {
            for y in 625..<928 {
                for x in 0..<313 {
                    if y < 780 && (80...227).contains(x) {continue}
                    let src = y*rep.bytesPerRow+x*4
                    let dst = src+dx*4
                    for channel in 0...3 {p[dst+channel] = p[src+channel]}
                }
            }
        }
        try Appearance.gaze(url.deletingLastPathComponent().appendingPathComponent("box-concepts.png"),atlas:rep)
        guard let cg = rep.cgImage else { throw NSError(domain:"Maodu",code:9) }
        return try (0..<16).map { i in
            let col = i%4, row = i/4
            let left = col*314
            let rect = CGRect(x:left,y:top[row],width:min(314,1254-left),height:top[row+1]-top[row])
            guard let tile = cg.cropping(to:rect),
                  let ctx = CGContext(data:nil,width:313,height:313,bitsPerComponent:8,bytesPerRow:1252,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {
                throw NSError(domain:"Maodu",code:10)
            }
            let sx = 313.0/CGFloat(widths[i]), sy = sx*192/208
            let dest = CGRect(x:156.5-CGFloat(centerX[i]-left)*sx,
                              y:11-CGFloat(top[row+1]-floorY[i])*sy,
                              width:rect.width*sx,height:rect.height*sy)
            ctx.interpolationQuality = .high
            ctx.draw(tile,in:dest)
            guard let result = ctx.makeImage() else {throw NSError(domain:"Maodu",code:11)}
            return result
        }
    }
}

enum Habit:Int,CaseIterable {
    case pat,chin,lift,land,nap,yawn,stretch,wash,box,bed,tail,roll,dance,innocent,dizzy
    var duration:Double {
        switch self {
        case .lift: return .infinity
        case .land: return 0.48
        case .nap,.bed: return 28
        case .box: return 6
        case .dance,.tail,.roll: return 3.6
        case .wash: return 2.6
        default: return 1.45
        }
    }
}

struct Moment {
    let kind:Habit
    let start:Double
    var automatic = false
    func sample(_ now:Double) -> Pose? {
        let t = max(0,now-start)
        guard t < kind.duration else {return nil}
        let tile:Int
        switch kind {
        case .pat: tile = 0
        case .chin: tile = 1
        case .lift: tile = 2 + Int(t*4)%2
        case .land: tile = t < 0.18 ? 6:15
        case .nap: tile = t < 1 ? 5 : t > 26.5 ? 6:4
        case .yawn: tile = 5
        case .stretch: tile = 6
        case .wash: tile = t.truncatingRemainder(dividingBy:0.82) < 0.64 ? 7:0
        case .box: tile = [8,9,10,9,8,9,10,10][min(7,Int(t/0.75))]
        case .bed: tile = 11
        case .tail: tile = 12
        case .roll: tile = 13
        case .dance: tile = 14
        case .innocent: tile = 15
        case .dizzy: tile = 15
        }
        return Pose(row:11,column:tile)
    }
    func motion(_ now:Double) -> Float {
        let t = now-start
        switch kind {
        case .nap,.bed: return Float(sin(t*2.35)*10).rounded()/10
        case .lift: return Float(sin(t*7))
        case .dizzy: return Float(sin(t*16)*max(0,1-t/duration))
        case .pat,.chin,.wash: return Float(sin(t*6))
        case .tail: return Float(sin(t*9))
        case .roll,.dance: return Float(max(0,min(1,t/duration)))
        default:return 0
        }
    }
    var duration:Double { kind.duration }
}

struct Touch {
    var down:Double?
    var target:Habit?
    var lifted = false
    var lastTap = -100.0
    var taps = 0
    var lastX:CGFloat = 0
    var direction = 0
    var turns = 0
    var lastTurn = -100.0
    static func zone(x:CGFloat,y:CGFloat) -> Habit? {
        if y > 0.72 {return .pat}
        if y > 0.54 {return .chin}
        if x > 0.68 {return .tail}
        if y > 0.24 {return .roll}
        return nil
    }
    mutating func begin(_ p:NSPoint, frame:NSRect, time:Double) {
        down = time; lifted = false; lastX = p.x; turns = 0; direction = 0
        target = frame.contains(p) ? Self.zone(x:(p.x-frame.minX)/frame.width,y:(p.y-frame.minY)/frame.height) : nil
    }
    mutating func move(_ x:CGFloat,at time:Double) {
        guard abs(x-lastX)>18 else {return}
        let d = x>lastX ? 1:-1
        if time-lastTurn > 0.45 { turns = 0 }
        if direction != 0 && direction != d { turns += 1 }
        direction = d; lastX = x; lastTurn = time
    }
    mutating func rapid(_ now:Double) -> Bool {
        taps = now-lastTap < 0.48 ? taps+1:1; lastTap = now
        if taps >= 3 {taps = 0; return true}
        return false
    }
}

extension Companion {
    func clearMoment() {
        if moment != nil {
            moment = nil; petView.habit = nil; petView.motion = 0
            petView.pose = Pose(row:0,column:0)
        }
    }
    func performHabit(_ kind:Habit,at time:Double,automatic:Bool = false) {
        guard !isPaused,!reduceMotion,!hidden,!displaySleeping else {return}
        stopTrip(); bringOutOfHiding()
        lookStarted = nil; curiosity = Curiosity()
        playback.play(0,now:time)
        moment = Moment(kind:kind,start:time,automatic:automatic)
        petView.motion = 0
        petView.habit = kind
        petView.pose = moment!.sample(time)!
        scheduleGesture()
    }
    func processLife(_ t:Double,_ p:NSPoint) -> Bool {
        if touchEnabled,let down = touch.down,!petView.dragging,!touch.lifted,t-down >= 0.5 {
            touch.lifted = true; performHabit(.lift,at:t)
        }
        if zoom == nil && lookStarted == nil && secretTick(t,p) {return true}
        if let m = moment {
            if m.automatic && m.kind == .nap && !clickThrough && panel.frame.contains(p) {
                clearMoment(); rest(); return false
            }
            if let pose = m.sample(t) {
                petView.pose = pose; petView.motion = m.motion(t)
                return true
            }
            clearMoment(); scheduleGesture(); rest()
        }
        return false
    }
    func releaseTouch(moved:Bool) {
        let lifted = touch.lifted
        touch.down = nil; touch.lifted = false
        if moved || lifted {
            clearMoment(); dragFinished()
            if edgeDock == nil && touchEnabled {
                if touch.turns >= 3 && now-touch.lastTurn < 0.6 {performHabit(.dizzy,at:now)}
                else if lifted {performHabit(.land,at:now)}
            }
        } else if touchEnabled && touch.rapid(now) { play(5) }
        else if touchEnabled, let kind = touch.target {performHabit(kind,at:now)}
        else {play(3)}
    }
    @objc func chooseHabit(_ sender:NSMenuItem) {
        if let kind = Habit(rawValue:sender.tag) {performHabit(kind,at:now)}
    }
    @objc func switchTouch() {
        touchEnabled.toggle(); defaults.set(touchEnabled,forKey:"touchEnabled")
        touch = Touch(); clearMoment()
    }
    @objc func wakePet() { clearMoment(); play(3) }
    func lifeMenu() -> NSMenuItem {
        let root = item("Maodu’s day",nil), sub = NSMenu()
        sub.addItem(item("Touch reactions",#selector(switchTouch),checked:touchEnabled))
        sub.addItem(item("Daily routine",#selector(switchDay),checked:routine.enabled))
        sub.addItem(item("Midnight zoomies",#selector(switchMidnight),checked:routine.midnight))
        sub.addItem(item("Wake up",#selector(wakePet)))
        sub.addItem(.separator())
        let list:[(String,Habit)] = [("Head pats",.pat),("Chin rub",.chin),("Nap",.nap),("Yawn",.yawn),("Stretch",.stretch),("Wash face",.wash)]
        for (name,kind) in list {sub.addItem(item(name,#selector(chooseHabit(_:)),tag:kind.rawValue))}
        root.submenu = sub; return root
    }
}
