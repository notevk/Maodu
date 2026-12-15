import AppKit
import ImageIO

func checkCuriosity(_ check: (Bool,String)->Void) {
    let frame = NSRect(x:-600,y:30,width:160,height:173)
    func point(_ sector: CGFloat, _ radius: CGFloat = 1.5) -> NSPoint {
        let angle = sector * CGFloat.pi / 8
        return NSPoint(x:frame.midX + sin(angle)*frame.width*radius,
                       y:frame.minY + frame.height*0.74 + cos(angle)*frame.width*radius)
    }
    var c = Curiosity()
    func sample(_ t:Double, _ s:CGFloat, _ r:CGFloat = 1.5) -> Pose? {
        c.update(at:t,pointer:point(s,r),frame:frame)
    }
    for n in 0..<16 {
        check(sample(Double(n)*0.1,CGFloat(n)) == Pose(row:9+n/8,column:n%8),"sector \(n)")
    }
    check(sample(2,0)?.column == 0,"wrap around")
    check(sample(2.1,0.57)?.column == 0,"sector jitter")
    check(sample(2.11,1)?.column == 1,"cross threshold")
    check(sample(2.12,4)?.column == 1,"turn rate")
    check(sample(2.3,4,0.01)?.column == 1,"nose dead zone")
    check(sample(2.4,4,0.6)?.row == 9,"first look")
    check(sample(2.7,4,0.6)?.row == 6,"paw")
    check(sample(4.6,4,0.6)?.row == 7,"tilt")
    check(sample(6,4,0.6) == nil && sample(9,4,0.6) == nil,"release stationary cursor")
    check(sample(10,8,0.6)?.row == 10 && sample(10.4,8,0.6)?.row == 10,"one greeting per visit")
    check(sample(11,8,2.45) != nil,"distance hysteresis")
    check(sample(12,8,3) != nil && sample(12.3,8,3) == nil,"leave delay")
    check(sample(13,8,2.45) == nil,"stay away")
    check(sample(14,8,0.6) != nil && sample(14.3,8,0.6)?.row == 6,"new visit")
}

func curiosityDemo(_ path:String) throws {
    let art = try Artwork(url: URL(fileURLWithPath:"Resources/maodu-spritesheet.png"))
    let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath:path) as CFURL,"com.compuserve.gif" as CFString,80,nil)!
    CGImageDestinationSetProperties(file,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    var c = Curiosity()
    let frame = NSRect(x:144,y:64,width:192,height:208)
    for n in 0..<80 {
        let t = Double(n)*0.1
        let angle = min(1,t/3.0)*4.8 - 2.64
        let radius = max(122, min(190, 190-(t-3)*136)) + max(0,t-7)*450
        let p = NSPoint(x:240+sin(angle)*radius,y:218+cos(angle)*min(radius,105))
        let pose = c.update(at:t,pointer:p,frame:frame) ?? Pose(row:0,column:0)
        let ctx = CGContext(data:nil,width:480,height:352,bitsPerComponent:8,bytesPerRow:1920,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red:0.11,green:0.16,blue:0.22,alpha:1));ctx.fill(CGRect(x:0,y:0,width:480,height:352))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        PetRenderer.draw(artwork:art,pose:pose,peek:nil,headFraction:0,edge:nil,clip:nil,bounds:frame)
        NSGraphicsContext.restoreGraphicsState()
        ctx.setFillColor(CGColor(red:1,green:0.77,blue:0.35,alpha:1))
        ctx.fillEllipse(in:CGRect(x:p.x-5,y:p.y-5,width:10,height:10))
        let image = ctx.makeImage()!
        CGImageDestinationAddImage(file,image,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.1]] as CFDictionary)
        if n == 61 {try NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+".png"))}
    }
    if !CGImageDestinationFinalize(file) { throw NSError(domain:"preview",code:1) }
}
