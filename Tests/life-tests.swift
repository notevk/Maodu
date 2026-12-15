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
    let size = NSSize(width:144,height:156)
    for col in 0..<16 {
        let pose = Pose(row:11,column:col)
        check(!art.isOpaque(pose,point:.zero,size:size) && art.isOpaque(pose,point:NSPoint(x:72,y:65),size:size),"life alpha \(col)")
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
}
