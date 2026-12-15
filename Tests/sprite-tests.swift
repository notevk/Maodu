import AppKit

func checkSprites(_ check: (Bool,String)->Void) throws {
    let path = URL(fileURLWithPath: "Resources/maodu-spritesheet.png")
    let art = try Artwork(url: path)
    let raw = NSImage(contentsOf: path)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    func render(_ image: CGImage, _ row: Int, _ col: Int) -> CGContext {
        let ctx = CGContext(data:nil,width:192,height:208,bitsPerComponent:8,bytesPerRow:768,
            space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image.cropping(to:CGRect(x:192*col,y:208*row,width:192,height:208))!, in:CGRect(x:0,y:0,width:192,height:208))
        return ctx
    }
    let preview = CGContext(data:nil,width:768,height:416,bitsPerComponent:8,bytesPerRow:3072,
        space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    for (row,count) in Artwork.counts.enumerated() {
        for col in 0..<count {
            let original = render(raw,row,col), fixed = render(art.sheet,row,col)
            do {
                let before = art.sheet.cropping(to:CGRect(x:col*192,y:row*208,width:192,height:208))!
                let after = art.image(Pose(row:row,column:col)).cgImage(forProposedRect:nil,context:nil,hints:nil)!
                let a = render(before,0,0), b = render(after,0,0)
                withExtendedLifetime((a,b)) {
                    let src = a.data!.assumingMemoryBound(to:UInt8.self)
                    let dst = b.data!.assumingMemoryBound(to:UInt8.self)
                    var tonal = 0, alpha = 0
                    for j in stride(from:0,to:192*208*4,by:4) {
                        if src[j+3] != dst[j+3] {alpha += 1}
                        if src[j+3] == 255 && src[j+1] < 100 && dst[j+1] > src[j+1] {tonal += 1}
                    }
                    check(alpha == 0 && tonal > 500,"seated tone and alpha row \(row) \(col)")
                }
            }
            withExtendedLifetime((original,fixed)) {
                let a = original.data!.assumingMemoryBound(to:UInt8.self)
                let b = fixed.data!.assumingMemoryBound(to:UInt8.self)
                var bad = 0, changedAlpha = 0, unexpected = 0, leg = 0
                for i in stride(from:0,to:192*208*4,by:4) {
                    let spill = Int(min(a[i],a[i+2])) - Int(a[i+1])
                    if spill > 40 && i/768 > 155 { leg += 1 }
                    if Int(min(b[i],b[i+2])) - Int(b[i+1]) > 8 { bad += 1 }
                    if a[i+3] != b[i+3] { changedAlpha += 1 }
                    let x = row == 1 ? 191 - (i/4 % 192) : (i/4 % 192)
                    let paw = [1,2].contains(row) && col == 2 && (99...112).contains(x) && (172...181).contains(i/768)
                    if paw && b[i+2] >= b[i+1] && Int(b[i]) > Int(b[i+1])+12 { bad += 1 }
                    if !paw && spill <= 8 && (a[i] != b[i] || a[i+1] != b[i+1] || a[i+2] != b[i+2]) { unexpected += 1 }
                }
                check(bad == 0 && changedAlpha == 0 && unexpected == 0,"key, opacity and unaffected colours \(row)/\(col)")
                if col == 2 && [1,2].contains(row) {
                    check(leg > 0,"reproduce original leg spill \(row)")
                    for n in 0..<4 {
                        let rect = CGRect(x:n*192,y:(row-1)*208,width:192,height:208)
                        preview.setFillColor(gray:n<2 ? 0.12 : 0.95,alpha:1)
                        preview.fill(rect)
                        preview.draw((n%2 == 0 ? original : fixed).makeImage()!,in:rect)
                    }
                }
            }
        }
    }
    if let output = ProcessInfo.processInfo.environment["MAODU_PREVIEW"] {
        try NSBitmapImageRep(cgImage:preview.makeImage()!).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:output))
    }
}
