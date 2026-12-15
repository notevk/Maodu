import AppKit
import ImageIO

func checkExplorer(_ check:(Bool,String)->Void) {
    let area = NSRect(x:-1600,y:20,width:1440,height:900)
    for w:CGFloat in [120,160,192,240] {
        for radius in [0,1,3] {
            for right in [true,false] {
                let f = NSRect(x:area.midX-w/2,y:24,width:w,height:w*208/192)
                let route = Outing.plan(frame:f,area:area,home:f.minX,radius:radius,right:right,length:2.6,dash:right,pause:1,peek:true,now:0)!
                let samples = (0..<100).compactMap { route.sample(route.duration*Double($0)/100) }
                check(samples.count == 100 && samples.allSatisfy { $0.x >= area.minX && $0.x+w <= area.maxX && (radius == 0 || abs($0.x-f.minX) <= w*CGFloat(radius)) }, "stay in range \(w)/\(radius)/\(right)")
                check(route.sample(0.5)?.pose.row == (right ? 1 : 2) && route.sample(route.duration) == nil,"direction and finish")
                let t = 0.45+route.travel/2
                check(route.sample(t+0.1)?.x == route.sample(t+0.9)?.x && route.sample(t+0.1)?.pose != route.sample(t+0.9)?.pose,"stop and turn")
            }
        }
    }
    let f = NSRect(x:-1600,y:30,width:160,height:173)
    func plan(_ a:NSRect, _ r:Bool) -> Outing? {
        Outing.plan(frame:f,area:a,home:-1600,radius:1,right:r,length:2,dash:false,pause:0,peek:true,now:0)
    }
    check(plan(area,false)?.end == -1440,"turn away from edge")
    check(plan(f,true) == nil,"no room")
    var dock = EdgeDock(edge:.left,frame:f,workspace:area,now:0)
    let away = NSPoint(x:-800,y:400)
    _ = dock.update(at:0.5,pointer:away,animated:true)
    _ = dock.update(at:6,pointer:away,animated:true)
    check(dock.phase == .peeking,"manual docking waits")
    dock.autoReturn = true
    _ = dock.update(at:6.1,pointer:away,animated:true)
    check(dock.phase == .popping && dock.update(at:7,pointer:away,animated:true) == nil,"spontaneous peek returns")
}

func explorerDemo(_ path:String) throws {
    let art = try Artwork(url:URL(fileURLWithPath:"Resources/maodu-spritesheet.png"))
    let peek = NSImage(contentsOfFile:"Resources/maodu-peek.png")!
    let area = NSRect(x:0,y:0,width:540,height:212)
    let f = NSRect(x:32,y:22,width:144,height:156)
    let route = Outing.plan(frame:f,area:area,home:32,radius:3,right:true,length:2,dash:false,pause:1.2,peek:true,now:0)!
    var dock = EdgeDock(edge:.right,frame:NSRect(x:396,y:22,width:144,height:156),workspace:area,now:route.duration)
    dock.autoReturn = true
    let count = Int((route.duration+6)*12)
    let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,"com.compuserve.gif" as CFString,count,nil)!
    CGImageDestinationSetProperties(file,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    for n in 0..<count {
        let t = Double(n)/12
        let step = route.sample(t)
        let edge = step == nil ? dock.update(at:t,pointer:.zero,animated:true) : nil
        let hop = dock.phase == .popping && edge != nil
        let pose = step?.pose ?? (hop ? Playback(row:4,started:dock.started).pose(at:t) : Pose(row:0,column:0))
        let origin = step.map{NSPoint(x:$0.x,y:22)} ?? edge?.origin ?? dock.expandedFrame.origin
        let ctx = CGContext(data:nil,width:540,height:212,bitsPerComponent:8,bytesPerRow:2160,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red:0.11,green:0.16,blue:0.22,alpha:1));ctx.fill(area)
        ctx.translateBy(x:origin.x,y:origin.y)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        PetRenderer.draw(artwork:art,pose:pose,peek:peek,headFraction:edge?.headFraction ?? 0,edge:.right,clip:nil,bounds:NSRect(origin:.zero,size:f.size))
        NSGraphicsContext.restoreGraphicsState()
        let image = ctx.makeImage()!
        CGImageDestinationAddImage(file,image,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.08]] as CFDictionary)
        if [15,80,130].contains(n) {try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"\(n).png"))}
    }
    if !CGImageDestinationFinalize(file) { throw NSError(domain:"preview",code:1) }
}
