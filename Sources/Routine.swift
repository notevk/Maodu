import AppKit

struct Routine {
    var enabled = true
    var midnight = false
    var nextCheck = 0.0
    var nextActivity = 0.0
    var hour = 12
    var lastMorning = ""
    var lastDash = ""
    var quiet:Bool { enabled && (hour >= 22 || hour < 7 || (12..<14).contains(hour)) }
    var delay:Double { quiet ? 3 : 1 }
    static func choice(hour:Int,roll:Int) -> Habit {
        switch hour {
        case 7..<10: return roll < 5 ? .stretch:.yawn
        case 12..<14,22...23,0..<7: return roll < 8 ? .nap:.yawn
        case 18..<21: return roll < 5 ? .wash:.stretch
        default: return roll < 6 ? .wash:.yawn
        }
    }
}

extension Companion {
    func checkDay(_ t:Double,_ pointer:NSPoint) -> Bool {
        guard routine.enabled, t >= routine.nextCheck, petView.mouseStart == nil, trip == nil,
              playback.row == 0, lookStarted == nil, zoom == nil else {return false}
        routine.nextCheck = t+2
        let date = Date(), cal = Calendar.current
        let day = String(Int(cal.startOfDay(for:date).timeIntervalSince1970))
        routine.hour = cal.component(.hour,from:date)
        if (7..<10).contains(routine.hour), routine.lastMorning != day {
            routine.lastMorning = day; defaults.set(day,forKey:"lastMorning")
            play(3); return true
        }
        guard t >= routine.nextActivity, !panel.frame.insetBy(dx:-size,dy:-size).contains(pointer) else {return false}
        routine.nextActivity = t+Double.random(in:routine.quiet ? 65...120 : 100...200)*nature.pace
        if routine.midnight && routine.hour < 2 && routine.lastDash != day && !clickThrough && frequency != 0 {
            routine.lastDash = day; defaults.set(day,forKey:"lastDash")
            if Int.random(in:0..<5) == 0 {goCrazyNow(); return true}
        }
        let action = Routine.choice(hour:routine.hour,roll:Int.random(in:0..<10))
        performHabit(action,at:t,automatic:true)
        return true
    }
    @objc func switchDay() {
        routine.enabled.toggle(); defaults.set(routine.enabled,forKey:"dayEnabled")
        if moment?.automatic == true {clearMoment()}
        rest()
    }
    @objc func switchMidnight() {
        routine.midnight.toggle(); defaults.set(routine.midnight,forKey:"midnight")
    }
}
