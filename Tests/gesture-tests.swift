import AppKit
import ImageIO

func checkGestures(_ art:Artwork,_ check:(Bool,String)->Void) throws {
    let path = ProcessInfo.processInfo.environment["LIFE_DEMO"]
    let file = path.map { CGImageDestinationCreateWithURL(URL(fileURLWithPath:$0+"-motion.gif") as CFURL,"com.compuserve.gif" as CFString,72,nil)! }
    if let file { CGImageDestinationSetProperties(file,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary) }
    let width = 192, h = 208
    var baseline = [[Bool](),[Bool]()], clipped = [false,false], flipped = [false,false]
    for n in 0..<72 {
        let t = Double(n)/20
        let ctx = CGContext(data:nil,width:384,height:h,bitsPerComponent:8,bytesPerRow:1536,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
        for (j,kind) in [Habit.roll,.dance].enumerated() {
            let m = Moment(kind:kind,start:0)
            let rect = NSRect(x:j*width,y:0,width:width,height:h)
            PetRenderer.draw(artwork:art,pose:m.sample(t)!,peek:nil,headFraction:0,edge:nil,clip:rect,bounds:rect,habit:kind,motion:m.motion(t))
            let p = ctx.data!.assumingMemoryBound(to:UInt8.self)
            var direct = 0, reverse = 0
            for y in 0..<h {for x in 0..<width {
                let a = p[y*1536+(j*width+x)*4+3]
                if a > 48 && (x==0 || x==191 || y==0 || y==207) {clipped[j] = true}
                if n == 0 {baseline[j].append(a > 128)}
                if a > 128 {
                    if baseline[j][y*width+x] {direct += 1}
                    if n > 0 && baseline[j][y*width+191-x] {reverse += 1}
                }
            }}
            if reverse >= direct {flipped[j] = true}
        }
        NSGraphicsContext.restoreGraphicsState()
        if let file {
            ctx.setBlendMode(.destinationOver)
            ctx.setFillColor(CGColor(red:0.095,green:0.145,blue:0.20,alpha:1))
            ctx.fill(CGRect(x:0,y:0,width:384,height:h))
            CGImageDestinationAddImage(file,ctx.makeImage()!,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:0.05]] as CFDictionary)
        }
    }
    for j in 0...1 {
        check(!clipped[j],"gesture clear border \(j)")
        check(!flipped[j],"gesture stable facing \(j)")
    }
    if let file {precondition(CGImageDestinationFinalize(file))}
}
