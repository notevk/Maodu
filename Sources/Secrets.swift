import AppKit

// Observe only the pointer sample already used for hit testing. Do not
// interpret this as real keyboard inactivity or store pointer history.
struct Secrets {
    var enabled = true
    private var anchor: NSPoint?
    private var stillSince = 0.0
    private var available = 0.0
    enum Event { case none, perform, caught }
    mutating func reset() {anchor = nil}
    mutating func sample(_ pointer:NSPoint,at time:Double,busy:Bool,performing:Bool) -> Event {
        guard enabled else {return .none}
        if let point = anchor {
            if hypot(point.x-pointer.x,point.y-pointer.y) > 4 {
                anchor = pointer; stillSince = time
                return performing ? .caught:.none
            }
        } else {anchor = pointer; stillSince = time}
        guard !busy,!performing,time-stillSince >= 45,time >= available else {return .none}
        available = time + 180
        return .perform
    }
}

extension Companion {
    func secretTick(_ t:Double,_ p:NSPoint) -> Bool {
        guard secrets.enabled,!clickThrough,!testing || simulateSecrets else {return false}
        let busy = moment != nil || playback.row != 0 || trip != nil || petView.mouseStart != nil ||
            panel.frame.insetBy(dx:-size,dy:-size).contains(p)
        let performing = moment?.automatic == true && moment?.kind.isSecret == true
        switch secrets.sample(p,at:t,busy:busy,performing:performing) {
        case .none: return false
        case .caught:
            performHabit(.innocent,at:t)
        case .perform:
            let choices:[Habit] = routine.quiet ? [.bed,.bed,.box,.roll] : [.tail,.dance,.roll,.box,.bed]
            performHabit(choices.randomElement()!,at:t,automatic:true)
        }
        return true
    }
    @objc func toggleSecrets() {
        secrets.enabled.toggle(); secrets.reset()
        defaults.set(secrets.enabled,forKey:"secretLife")
        if moment?.automatic == true && moment?.kind.isSecret == true {clearMoment()}
    }
    func secretsMenu() -> NSMenuItem {
        let root = item("Secret Life",nil), sub = NSMenu()
        sub.addItem(item("Play when pointer rests",#selector(toggleSecrets),checked:secrets.enabled))
        sub.addItem(.separator())
        let list:[(String,Habit)] = [("Cardboard box",.box),("Cozy bed",.bed),("Chase tail",.tail),("Belly up",.roll),("Happy dance",.dance),("Who, me?",.innocent)]
        for (name,kind) in list {sub.addItem(item(name,#selector(chooseHabit(_:)),tag:kind.rawValue))}
        root.submenu = sub; return root
    }
}

extension Habit {
    var isSecret: Bool { [.box,.bed,.tail,.roll,.dance].contains(self) }
}
