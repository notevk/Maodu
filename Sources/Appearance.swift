import AppKit

enum Appearance {
    // Retain every outline and coverage value. Use the seated curve for the
    // original sheet. Roll off extra highlights per sequence, never per frame.
    static func seatedTone(_ image:CGImage, row:Int) throws -> CGImage {
        let w = image.width, h = image.height
        guard let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let p = c.data?.assumingMemoryBound(to:UInt8.self) else {throw NSError(domain:"Maodu",code:12)}
        c.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        let shoulder = [0,0,0,5,5,11,1,0,0,6,5][row]
        for i in stride(from:0,to:w*h*4,by:4) {
            let a = Int(p[i+3])
            if a == 0 {continue}
            let g = Int(p[i+1])
            let lift = max(0,min(a*24/255,(a-g)*12/100,g*2))
            let trim = min(a*shoulder/255, max(0,g-a*155/255)*shoulder/71)
            for k in 0..<3 {
                let value = Int(p[i+k])
                p[i+k] = UInt8(max(0,min(a,value+lift-trim+(g-value)/8)))
            }
        }
        guard let result = c.makeImage() else {throw NSError(domain:"Maodu",code:13)}
        return result
    }

    // The left portrait (A) is a single face, registered at the eye line.
    // Feather only at the fur boundary, retaining the original silhouette.
    static func gaze(_ url:URL, atlas:NSBitmapImageRep) throws {
        guard let src = NSBitmapImageRep(data:try Data(contentsOf:url))?.cgImage,
              let p = atlas.bitmapData,src.width == 2022,src.height == 778,
              let face = src.cropping(to:CGRect(x:92,y:88,width:500,height:470)),
              let c = CGContext(data:nil,width:146,height:137,bitsPerComponent:8,bytesPerRow:584,
                  space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let q = c.data?.assumingMemoryBound(to:UInt8.self) else {throw NSError(domain:"Maodu",code:14)}
        c.interpolationQuality = .high
        c.draw(face,in:CGRect(x:0,y:0,width:146,height:137))
        for (x,y) in [(468,766),(782,718)] {
            for dy in -55...57 {
                for dx in -63...63 {
                    let u = Double(abs(dx))/63, v = Double(abs(dy))/56
                    let lid = 775.5-Double(dx*dx)*0.0037-Double(y+dy)
                    let weight = min(1,lid,(1-u*u*u-v*v*v)*3.5)
                    if weight <= 0 {continue}
                    let k = (y+dy)*atlas.bytesPerRow+(x+dx)*4
                    let j = ((73+dy)*146+73+dx)*4
                    if p[k+3] < 128 || Int(p[k])-Int(p[k+1]) > 55 {continue}
                    for channel in 0..<3 {
                        let orig = Double(p[k+channel])
                        p[k+channel] = UInt8((orig+(Double(q[j+channel])-orig)*weight).rounded())
                    }
                }
            }
        }
    }
}
