import AppKit
func checkDetail(_ art:Artwork, _ check:(Bool,String)->Void) throws {
    check([0,120,160,180,192,240].map {PetSize.width($0)} == [180,120,180,180,180,180],"size migration")
    check(PetSize.choices.map{$0.1} == [120,180],"size list")
    for (r,count) in (Artwork.counts+[16]).enumerated() {
        for col in 0..<count {
            let pose = Pose(row:r,column:col)
            let frame = art.displayImage(pose,width:180)
            let cg = frame.cgImage(forProposedRect:nil,context:nil,hints:nil)!
            check(cg.width==360 && cg.height==390 && frame === art.displayImage(pose,width:180)
                && art.image(pose) === art.displayImage(pose,width:120),"Retina and Small \(r)/\(col)")
            let rep = NSBitmapImageRep(cgImage:cg)
            check(rep.colorAt(x:0,y:0)!.alphaComponent < 0.01 && rep.colorAt(x:359,y:389)!.alphaComponent < 0.01,"clear corners \(r)/\(col)")
        }
    }
    guard let path = ProcessInfo.processInfo.environment["LIFE_DEMO"] else {return}
    let ctx = CGContext(data:nil,width:720,height:780,bitsPerComponent:8,bytesPerRow:2880,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x:2,y:2)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
    NSGraphicsContext.current?.imageInterpolation = .high
    for (i,p) in [Pose(row:0,column:0),Pose(row:3,column:1)].enumerated() {
        ctx.setFillColor(gray:i==0 ? 0.13:0.94,alpha:1)
        ctx.fill(CGRect(x:0,y:195*(1-i),width:360,height:195))
        art.image(p).draw(in:NSRect(x:0,y:195*(1-i),width:180,height:195),from:.zero,operation:.sourceOver,fraction:1)
        PetRenderer.draw(artwork:art,pose:p,peek:nil,headFraction:0,edge:nil,clip:nil,bounds:NSRect(x:180,y:195*(1-i),width:180,height:195))
    }
    NSGraphicsContext.restoreGraphicsState()
    try NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path+"-retina.png"))
}
