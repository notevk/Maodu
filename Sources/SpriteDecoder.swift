import AppKit

// Decode the original magenta-keyed sprite atlas once. The PNG's alpha
// already describes the silhouette, but some edge samples still contain
// the key colour. Work in premultiplied sRGB so faint fringes stay faint.
enum SpriteDecoder {
    static func decode(_ source: CGImage) throws -> CGImage {
        let w = source.width, h = source.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue),
            let data = ctx.data else { throw NSError(domain: "Maodu", code: 5) }
        ctx.setBlendMode(.copy)
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
        let rgba = data.assumingMemoryBound(to: UInt8.self)
        for i in stride(from: 0, to: w*h*4, by: 4) {
            let green = Int(rgba[i+1])
            let spill = min(Int(rgba[i]), Int(rgba[i+2])) - green
            // Warm pink ears have red > green but not excess blue.
            // Roll off small deviations continuously at the noise floor.
            if spill > 8 {
                let removal = UInt8(spill - 8)
                rgba[i] -= removal
                rgba[i+2] -= removal
            }
        }
        // In stride 3 a warmer red fringe survives the magenta key.
        // Limit secondary despill to the mirrored gaps between the paws.
        for (row, startX) in [(1, 79), (2, 99)] {
            for y in 172...181 {
                for x in startX...startX+13 {
                    let i = ((row * 208 + y) * w + 2 * 192 + x) * 4
                    let g = Int(rgba[i+1])
                    if Int(rgba[i+2]) >= g && Int(rgba[i]) > g + 12 {
                        rgba[i] = UInt8(g + 8)
                        rgba[i+2] = UInt8(g)
                    }
                }
            }
        }
        guard let result = ctx.makeImage() else { throw NSError(domain: "Maodu", code: 6) }
        return result
    }
}
