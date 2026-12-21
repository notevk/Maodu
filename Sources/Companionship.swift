import AppKit
import SwiftUI
import Combine
extension Companion: ObservableObject {}

enum Temperament: Int, CaseIterable {
    case mellow, classic, lively
    var pace:Double { [1.85,1,0.68][rawValue] }
    var gifts:[Habit] {
        switch self {
        case .mellow: return [.bed,.roll,.bed,.box]
        case .classic: return [.tail,.dance,.roll,.box,.bed]
        case .lively: return [.dance,.tail,.dance,.roll,.box]
        }
    }
    func title(_ zh:Bool) -> String {
        (zh ? ["慵懒","自然","活泼"] : ["Mellow","Natural","Lively"])[rawValue]
    }
}

enum Together {
    static var birthday:Date {
        Calendar(identifier:.gregorian).date(from:DateComponents(year:2019,month:2,day:18))!
    }
    static func age(on date:Date) -> Int {
        max(0,Calendar(identifier:.gregorian).dateComponents([.year],from:birthday,to:date).year ?? 0)
    }
    static func label(_ date:Date,zh:Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier:zh ? "zh_CN" : "en_US")
        f.calendar = Calendar(identifier:.gregorian)
        f.dateFormat = zh ? "yyyy年M月d日" : "MMM d, yyyy"
        return f.string(from:date)
    }
    static func days(_ first:Date, _ today:Date, calendar:Calendar = .current) -> Int {
        max(1,(calendar.dateComponents([.day],from:calendar.startOfDay(for:first),to:calendar.startOfDay(for:today)).day ?? 0)+1)
    }
}

extension Companion {
    var chinese:Bool { Locale.preferredLanguages.first?.hasPrefix("zh") == true }
    func loadCompanion() {
        let date = Date()
        if !testing {
            nature = Temperament(rawValue:defaults.object(forKey:"nature") as? Int ?? 1) ?? .classic
            together = defaults.object(forKey:"together") as? Date ?? date
            defaults.set(together,forKey:"together")
            if let end = defaults.object(forKey:"quietUntil") as? Date, end > date { quietUntil = end }
        }
    }
    func finishFirstMet(_ date:Date, confirmed:Bool) {
        guard confirmed, date <= Date() else {return}
        objectWillChange.send()
        together = Calendar.current.startOfDay(for:date)
        defaults.set(together,forKey:"together")
    }
    func editFirstMet(_ zh:Bool) {
        guard let window = settingsWindow, window.attachedSheet == nil else {return}
        let alert = NSAlert()
        alert.messageText = zh ? "设置相遇日" : "Set first meeting date"
        alert.informativeText = zh ? "从这一天开始计算陪伴天数。毛肚的生日单独记录。" : "Day one of your time together. Maodu’s birthday stays the same."
        let picker = NSDatePicker(frame:NSRect(x:0,y:0,width:220,height:30))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .yearMonthDay
        picker.calendar = Calendar(identifier:.gregorian)
        picker.maxDate = Date()
        picker.dateValue = min(together,Date())
        picker.sizeToFit()
        alert.accessoryView = picker
        alert.addButton(withTitle:zh ? "确认" : "Save").keyEquivalent = "\r"
        alert.addButton(withTitle:zh ? "取消" : "Cancel").keyEquivalent = "\u{1b}"
        alert.window.initialFirstResponder = picker
        alert.beginSheetModal(for:window) { [weak self] result in
            picker.window?.makeFirstResponder(nil)
            self?.finishFirstMet(picker.dateValue,confirmed:result == .alertFirstButtonReturn)
        }
    }
    func setNature(_ value:Temperament) {
        nature = value
        defaults.set(value.rawValue,forKey:"nature")
        rest(); scheduleGesture(); secrets.reset()
        routine.nextActivity = now + 55*value.pace
    }
    func setQuiet(_ minutes:Int) {
        quietUntil = minutes > 0 ? Date().addingTimeInterval(Double(minutes)*60) : nil
        defaults.set(quietUntil,forKey:"quietUntil")
        secrets.reset(); resetAttention()
        if minutes > 0 && petView.mouseStart == nil && edgeDock == nil {
            stopTrip(); lookStarted = nil
            playback.play(0,now:now); petView.pose = playback.pose(at:now)
        }
        rest(); scheduleGesture()
        routine.nextActivity = now + 55*nature.pace
        if quietUntil == nil && (7..<10).contains(Calendar.current.component(.hour,from:Date())) {
            routine.lastMorning = String(Int(Calendar.current.startOfDay(for:Date()).timeIntervalSince1970))
        }
    }
    func expireQuiet(_ date:Date) {
        if let end = quietUntil, end <= date { endQuiet() }
    }
    @objc func endQuiet() {setQuiet(0); objectWillChange.send()}
    func captureSettings(at folder:URL) {
        guard testing else {return}
        for zh in [true,false] {
            if !zh {setQuiet(25)}
            let host = NSHostingView(rootView:CompanionSettings(zh:zh,owner:self))
            let w = NSWindow(contentRect:NSRect(x:0,y:0,width:420,height:490),styleMask:.borderless,backing:.buffered,defer:false)
            w.contentView = host
            host.layoutSubtreeIfNeeded()
            if let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds) {
                host.cacheDisplay(in:host.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent(zh ? "settings.png":"quiet.png"))
            }
        }
        endQuiet()
    }
    func settingsView() -> NSView {
        NSHostingView(rootView:CompanionSettings(zh:chinese,owner:self))
    }
    @objc func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect:NSRect(x:0,y:0,width:420,height:490),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            window.title = "Maodu · 毛肚"
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        settingsWindow?.contentView = settingsView()
        NSApp.activate(ignoringOtherApps:true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

struct CompanionSettings:View {
    let zh:Bool
    @ObservedObject var owner:Companion
    func words(_ cn:String,_ en:String)->String { zh ? cn : en }
    var body:some View {
        TimelineView(.periodic(from:.now,by:15)) { clock in
            let date = clock.date
            let day = Together.days(owner.together,date)
            let quiet = (owner.quietUntil ?? .distantPast) > date
            VStack(alignment:.leading,spacing:16) {
                HStack(spacing:15) {
                    Image(nsImage:owner.artwork.displayImage(Pose(row:11,column:quiet ? 4:15),width:180))
                        .resizable().scaledToFit().frame(width:90,height:98)
                    VStack(alignment:.leading,spacing:6) {
                        Text(words("与毛肚相伴的第 \(day) 天","Day \(day) with Maodu")).font(.title2.bold())
                        let age = Together.age(on:date)
                        Text(words("生日 · 2019年2月18日 · \(age) 岁","Born Feb 18, 2019 · Age \(age)")).foregroundStyle(.secondary).font(.callout)
                        HStack(spacing:6) {
                            Text(words("相遇日","First met"))
                            Text(Together.label(owner.together,zh:zh))
                            Button(words("修改","Edit")) {owner.editFirstMet(zh)}.controlSize(.small)
                        }.font(.callout).fixedSize()
                    }
                }.padding(.horizontal,14).frame(maxWidth:.infinity,alignment:.leading)
                    .background(Color.teal.opacity(0.11),in:RoundedRectangle(cornerRadius:15))
                VStack(alignment:.leading,spacing:8) {
                    Text(words("毛肚的性格","Personality")).font(.headline)
                    Picker("",selection:Binding(get:{owner.nature.rawValue},set:{ owner.setNature(Temperament(rawValue:$0) ?? .classic); owner.objectWillChange.send() })) {
                        ForEach(Temperament.allCases,id:\.rawValue) { t in Text(t.title(zh)).tag(t.rawValue) }
                    }.labelsHidden().pickerStyle(.segmented)
                    Text([words("少出门，多窝一会儿，偶尔翻个肚皮。","Fewer walks, more time in bed and the occasional belly roll."),words("沿用熟悉的散步节奏，偶尔偷偷玩耍。","The familiar walking pace and a mix of secret games."),words("更常出门探险，喜欢追尾巴和跳舞。","More walks, tail chasing and dancing.")][owner.nature.rawValue]).foregroundStyle(.secondary).font(.callout)
                }
                Divider()
                VStack(alignment:.leading,spacing:8) {
                    HStack {
                        Text(words("安静陪伴","Quiet time")).font(.headline)
                        Spacer()
                        if quiet,let end = owner.quietUntil {
                            Text(end,style:.timer).monospacedDigit().foregroundColor(.teal).fixedSize()
                            Button(words("结束","End")) {owner.endQuiet()}
                        }
                    }
                    Text(words("暂停自主活动，毛肚仍会眨眼，也可以摸摸他。","Stops automatic activities. Maodu still blinks and responds to touch.")).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    HStack {
                        ForEach([25,50,90],id:\.self) { n in
                            Button {owner.setQuiet(n);owner.objectWillChange.send()} label:{ Text(words("\(n) 分钟","\(n) min")).frame(maxWidth:.infinity) }
                        }
                    }
                }
                Divider()
                HStack {
                    Text(words("桌宠大小","Size")).font(.headline)
                    Spacer()
                    Picker("",selection:Binding(get:{Int(owner.size)},set:{ v in let item = NSMenuItem();item.tag = v;owner.changeSize(item) })) {
                        Text("Small").tag(120)
                        Text("Regular").tag(180)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:192)
                }
                Text(words("相遇日需确认，其余设置自动保存在本机。","Save your first meeting date. Other settings autosave on this Mac.")).font(.caption).foregroundStyle(.secondary)
            }.padding(22).frame(width:420,height:490).background(Color(nsColor:.windowBackgroundColor)).tint(.teal)
        }
    }
}
