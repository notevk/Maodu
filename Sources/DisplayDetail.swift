import AppKit
import Accelerate

enum PetSize {
    static let choices = [("Small",120),("Regular",180)]
    static func width(_ saved:Double) -> CGFloat { saved == 120 ? 120 : 180 }
}

enum DisplayDetail {
    // Resample premultiplied colors and coverage together. Leave translucent
    // whiskers alone and limit luminance gain to keep dark stripes natural.
    static func regular(_ original:NSImage) -> NSImage {
        let w = 360, h = 390
        guard let image = original.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let space = CGColorSpace(name:CGColorSpace.sRGB) else { return original }
        func buffer(_ x:Int,_ y:Int) -> CGContext? {
            CGContext(data:nil,width:x,height:y,bitsPerComponent:8,bytesPerRow:x*4,
                      space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        guard let input = buffer(image.width,image.height),let output = buffer(w,h),
              let source = input.data,let pixels = output.data else {return original}
        defer {withExtendedLifetime(input) {}}
        input.draw(image,in:CGRect(x:0,y:0,width:image.width,height:image.height))
        var a = vImage_Buffer(data:source,height:UInt(image.height),width:UInt(image.width),rowBytes:input.bytesPerRow)
        var b = vImage_Buffer(data:pixels,height:UInt(h),width:UInt(w),rowBytes:output.bytesPerRow)
        guard vImageScale_ARGB8888(&a,&b,nil,vImage_Flags(kvImageHighQualityResampling)) == kvImageNoError else {return original}
        let p = pixels.assumingMemoryBound(to:UInt8.self)
        var luma = [Int16](repeating:0,count:w*h)
        for j in 0..<w*h {
            let i = j*4, alpha = p[i+3]
            for k in 0..<3 {p[i+k] = min(alpha,p[i+k])}
            luma[j] = Int16((Int(p[i])+2*Int(p[i+1])+Int(p[i+2]))/4)
        }
        for y in 1..<(h-1) {
            for j in (y*w+1)..<((y+1)*w-1) {
                let i = j*4
                guard p[i+3] >= 248, p[i-1] >= 248, p[i+7] >= 248,
                      p[i+3-4*w] >= 248, p[i+3+4*w] >= 248 else {continue}
                let sum = luma[j-1]+luma[j+1]+luma[j-w]+luma[j+w]
                let boost = max(-12,min(12,Int(4*luma[j]-sum)/6))
                for k in 0..<3 {p[i+k] = min(p[i+3],UInt8(clamping:Int(p[i+k])+boost))}
            }
        }
        guard let result = output.makeImage() else {return original}
        return NSImage(cgImage:result,size:NSSize(width:180,height:195))
    }
}
