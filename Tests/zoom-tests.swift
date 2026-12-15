import AppKit
import ImageIO

func checkZoom(_ check:(Bool,String)->Void) {
    for x:CGFloat in [-1200,-900,-160] {
        for radius in [0,1,3] {
            let f = NSRect(x:x,y:40,width:160,height:173)
            let z = Zoomies(base:f,area:NSRect(x:-1200,y:0,width:1200,height:360),home:x,radius:radius,now:10)!
            let frames = (0...300).map { z.frame(10+Double($0)/60) }
            check(frames.allSatisfy { z.stage.insetBy(dx:-0.01,dy:-0.01).contains($0.rect) },"zoom bounds")
            check(frames.contains{$0.rect.minY>80} && frames.contains{$0.pose.row==1} && frames.contains{$0.pose.row==2},"jump and turn")
            check(frames.last!.rect == f && !frames.last!.running,"settle at start")
        }
    }
}

func zoomDemo(_ path:String) throws {
    let art = try Artwork(url:URL(fileURLWithPath:"Resources/maodu-spritesheet.png"))
    let area = NSRect(x:0,y:0,width:720,height:296)
    let z = Zoomies(base:NSRect(x:32,y:14,width:144,height:156),area:area,home:32,radius:0,now:0)!
    let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,"com.compuserve.gif" as CFString,130,nil)!
    CGImageDestinationSetProperties(file,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    for n in 0..<130 {
        let t = Double(n)/25
        let ctx = CGContext(data:nil,width:720,height:296,bitsPerComponent:8,bytesPerRow:2880,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red:0.095,green:0.145,blue:0.20,alpha:1));ctx.fill(area)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        z.drawTrail(at:t,artwork:art,origin:.zero)
        let f = z.frame(t)
        PetRenderer.draw(artwork:art,pose:f.pose,peek:nil,headFraction:0,edge:nil,clip:nil,bounds:f.rect)
        NSGraphicsContext.restoreGraphicsState()
        let image = ctx.makeImage()!
        CGImageDestinationAddImage(file,image,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.04]] as CFDictionary)
        if [22,30,54].contains(n) {try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"\(n).png"))}
    }
    if !CGImageDestinationFinalize(file) { throw NSError(domain:"preview",code:1) }
}
