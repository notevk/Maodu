import AppKit
import ImageIO

func checkLife(_ check:(Bool,String)->Void) throws {
    var secrets = Secrets()
    check(secrets.sample(.zero,at:0,busy:false,performing:false) == .none,"start")
    check(secrets.sample(.zero,at:44,busy:false,performing:false) == .none,"wait")
    check(secrets.sample(.zero,at:46,busy:true,performing:false) == .none,"avoid interrupt")
    check(secrets.sample(.zero,at:47,busy:false,performing:false) == .perform,"start secret")
    check(secrets.sample(NSPoint(x:2,y:1),at:48,busy:true,performing:true) == .none,"ignore jitter")
    check(secrets.sample(NSPoint(x:20,y:1),at:49,busy:true,performing:true) == .caught,"caught")
    check(secrets.sample(NSPoint(x:20,y:1),at:110,busy:false,performing:false) == .none,"cooldown")
    secrets.enabled = false
    check(secrets.sample(.zero,at:300,busy:false,performing:false) == .none,"disabled")
    let art = try Artwork(url:URL(fileURLWithPath:"Resources/maodu-spritesheet.png"))
    let rep = NSBitmapImageRep(data:try Data(contentsOf:URL(fileURLWithPath:"Resources/life.png")))!
    let before = Array(UnsafeBufferPointer(start:rep.bitmapData!,count:rep.bytesPerRow*rep.pixelsHigh))
    try Appearance.gaze(URL(fileURLWithPath:"Resources/box-concepts.png"),atlas:rep)
    var unexpected = 0, changes = [0,0]
    for y in 0..<rep.pixelsHigh { for x in 0..<rep.pixelsWide {
        let i = y*rep.bytesPerRow+x*4
        let p = rep.bitmapData!
        if p[i+3] != before[i+3] { unexpected += 1 }
        if p[i] == before[i] && p[i+1] == before[i+1] && p[i+2] == before[i+2] {continue}
        if abs(x-468) <= 63 && (711...775).contains(y) { changes[0]+=1 }
        else if abs(x-782) <= 63 && (663...775).contains(y) { changes[1]+=1 }
        else { unexpected += 1 }
    }}
    check(unexpected == 0,"gaze preserves alpha and all other pixels")
    check(changes[0] > 2500 && changes[1] > 2500,"both A faces rendered")
    let size = NSSize(width:144,height:156)
    for col in 0..<16 {
        let pose = Pose(row:11,column:col)
        check(!art.isOpaque(pose,point:.zero,size:size) && art.isOpaque(pose,point:NSPoint(x:72,y:65),size:size),"life alpha \(col)")
    }
    let tiles = try LifeAtlas.load(URL(fileURLWithPath:"Resources/life.png"))
    for i in 0..<16 {
        let b = NSBitmapImageRep(cgImage:tiles[i])
        let border = (0..<313).allSatisfy { j in
            [(j,0),(j,312),(0,j),(312,j)].allSatisfy { (x,y) in (b.colorAt(x:x,y:y)?.alphaComponent ?? 1) < 0.08 }
        }
        check(border,"clear edge for pose \(i)")
    }
    for i in [9,10] {
        let a = NSBitmapImageRep(cgImage:tiles[8]), b = NSBitmapImageRep(cgImage:tiles[i])
        var changes = 0
        for y in stride(from:180,to:310,by:4) {for x in stride(from:10,to:300,by:4) {
            if a.colorAt(x:x,y:y) != b.colorAt(x:x,y:y) {changes += 1}
        }}
        check(changes == 0,"stationary Big Mac carton \(i)")
    }
    check(Touch.zone(x:0.5,y:0.8) == .pat,"pat")
    check(Touch.zone(x:0.5,y:0.6) == .chin,"chin")
    check(Touch.zone(x:0.8,y:0.4) == .tail,"tail")
    check(Touch.zone(x:0.5,y:0.35) == .roll,"belly")
    for hour in [0,6,12,13,22,23] {
        check(Routine.choice(hour:hour,roll:0) == .nap && Routine(hour:hour).delay == 3,"quiet hour")
    }
    check(Routine.choice(hour:8,roll:1) == .stretch,"morning")
    check(Routine.choice(hour:16,roll:0) == .wash,"groom")
    check(Routine(enabled:false,hour:1).delay == 1,"routine off")
    var touch = Touch()
    check(!touch.rapid(1) && !touch.rapid(1.2) && touch.rapid(1.4),"airplane ears")
    for i in 1...4 {touch.move(i%2 == 0 ? 0:100,at:Double(i)*0.15)}
    check(touch.turns == 3,"dizzy trigger")
    for kind in Habit.allCases where kind != .lift {
        let action = Moment(kind:kind,start:0)
        check(action.sample(0) != nil && action.sample(kind.duration) == nil,"finish \(kind)")
    }
    try checkGestures(art,check)
    try checkDetail(art,check)
    check(Temperament.mellow.pace > Temperament.classic.pace && Temperament.lively.pace < 1,"different cadence")
    check(!Temperament.mellow.gifts.contains(.dance) && Temperament.lively.gifts.contains(.dance),"preferred games")
    let calendar = Calendar(identifier:.gregorian)
    check(Together.label(Together.birthday,zh:true) == "2019年2月18日","birthday")
    let anniversary = calendar.date(from:DateComponents(year:2027,month:2,day:18))!
    check(Together.age(on:anniversary.addingTimeInterval(-1)) == 7 && Together.age(on:anniversary) == 8,"birthday rollover")
    let today = Date()
    check(Together.days(today,today)==1 && Together.days(today.addingTimeInterval(90000),today)==1,"first day and clock change")
    check(Together.days(Calendar.current.date(byAdding:.day,value:-99,to:today)!,today)==100,"hundred days")
    guard let path = ProcessInfo.processInfo.environment["LIFE_DEMO"] else {return}
    let atlas = CGContext(data:nil,width:576,height:624,bitsPerComponent:8,bytesPerRow:2304,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    atlas.setFillColor(CGColor(red:0.095,green:0.145,blue:0.20,alpha:1));atlas.fill(CGRect(x:0,y:0,width:576,height:624))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:atlas,flipped:false)
    for i in 0..<16 {
        PetRenderer.draw(artwork:art,pose:Pose(row:11,column:i),peek:nil,headFraction:0,edge:nil,clip:nil,bounds:NSRect(x:i%4*144,y:(3-i/4)*156,width:144,height:156))
    }
    NSGraphicsContext.restoreGraphicsState()
    try NSBitmapImageRep(cgImage:atlas.makeImage()!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+".png"))
    let strip = CGContext(data:nil,width:960,height:208,bitsPerComponent:8,bytesPerRow:3840,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    strip.setFillColor(CGColor(red:0.095,green:0.145,blue:0.20,alpha:1));strip.fill(CGRect(x:0,y:0,width:960,height:208))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:strip,flipped:false)
    for (i,pose) in [Pose(row:0,column:0),Pose(row:11,column:15),Pose(row:11,column:8),Pose(row:11,column:9),Pose(row:11,column:10)].enumerated() {
        PetRenderer.draw(artwork:art,pose:pose,peek:nil,headFraction:0,edge:nil,clip:nil,bounds:NSRect(x:i*192,y:0,width:192,height:208))
    }
    NSGraphicsContext.restoreGraphicsState()
    try NSBitmapImageRep(cgImage:strip.makeImage()!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"-strip.png"))
    for width in [120,160,180,240] {
        let h = width*208/192
        let screen = CGContext(data:nil,width:5*width,height:2*h,bitsPerComponent:8,bytesPerRow:20*width,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        for j in 0...1 {
            screen.setFillColor(gray:j == 0 ? 0.95:0.12,alpha:1)
            screen.fill(CGRect(x:0,y:j*h,width:width*5,height:h))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext:screen,flipped:false)
            for (k,pose) in [Pose(row:0,column:0),Pose(row:3,column:1),Pose(row:9,column:3),Pose(row:10,column:3),Pose(row:11,column:15)].enumerated() {
                PetRenderer.draw(artwork:art,pose:pose,peek:nil,headFraction:0,edge:nil,clip:nil,bounds:NSRect(x:k*width,y:j*h,width:width,height:h))
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        try NSBitmapImageRep(cgImage:screen.makeImage()!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"-\(width).png"))
    }
    let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath:path+".gif") as CFURL,"com.compuserve.gif" as CFString,96,nil)!
    CGImageDestinationSetProperties(file,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    for i in 0..<96 {
        let t = Double(i)/12
        let actions:[(Habit,Double)] = [(t < 1.4 ? .pat:t < 2.8 ? .chin:t < 5 ? .lift:t < 5.48 ? .land:.wash,t < 1.4 ? t:t < 2.8 ? t-1.4:t < 5 ? t-2.8:t < 5.48 ? t-5:t-5.48),(.nap,t < 6.5 ? t:t+20),(t<6 ? .box:.innocent,t<6 ? t:t-6)]
        let ctx = CGContext(data:nil,width:540,height:210,bitsPerComponent:8,bytesPerRow:2160,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red:0.095,green:0.145,blue:0.20,alpha:1));ctx.fill(CGRect(x:0,y:0,width:540,height:210))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        for (j,action) in actions.enumerated() {
            let m = Moment(kind:action.0,start:0)
            let rect = NSRect(x:j*180+10,y:action.0 == .lift ? 31:14,width:160,height:173)
            ctx.saveGState();ctx.translateBy(x:rect.minX,y:rect.minY)
            PetRenderer.draw(artwork:art,pose:m.sample(action.1) ?? Pose(row:0,column:0),peek:nil,headFraction:0,edge:nil,clip:nil,bounds:NSRect(origin:.zero,size:rect.size),habit:m.kind,motion:m.motion(action.1))
            ctx.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        CGImageDestinationAddImage(file,ctx.makeImage()!,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.08]] as CFDictionary)
    }
    precondition(CGImageDestinationFinalize(file))
    let box = CGImageDestinationCreateWithURL(URL(fileURLWithPath:path+"-box.gif") as CFURL,"com.compuserve.gif" as CFString,48,nil)!
    CGImageDestinationSetProperties(box,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    let m = Moment(kind:.box,start:0)
    for i in 0..<48 {
        let t = Double(i)/8
        let ctx = CGContext(data:nil,width:280,height:280,bitsPerComponent:8,bytesPerRow:1120,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red:0.095,green:0.145,blue:0.20,alpha:1));ctx.fill(CGRect(x:0,y:0,width:280,height:280))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        ctx.translateBy(x:20,y:10)
        PetRenderer.draw(artwork:art,pose:m.sample(t)!,peek:nil,headFraction:0,edge:nil,clip:nil,bounds:NSRect(x:0,y:0,width:240,height:260),habit:m.kind,motion:m.motion(t))
        NSGraphicsContext.restoreGraphicsState()
        CGImageDestinationAddImage(box,ctx.makeImage()!,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.125]] as CFDictionary)
    }
    precondition(CGImageDestinationFinalize(box))
}
