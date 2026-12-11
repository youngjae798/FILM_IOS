import UIKit
import ImageIO
import UniformTypeIdentifiers
import CoreImage

/// 8-bit sRGB RGBA pixels (alpha 255), the form FilmCore works on.
struct PixelImage: Sendable {
    let width: Int
    let height: Int
    let rgba: [UInt8]

    init(width: Int, height: Int, rgba: [UInt8]) {
        self.width = width; self.height = height; self.rgba = rgba
    }

    /// Decodes a photo file (JPEG, HEIC, PNG ...) with its orientation applied, scaled down so the long side is at most
    /// maxSide. ImageIO decodes straight to the small size, so a 48-megapixel photo does not need its full-size bitmap.
    init?(data: Data, maxSide: Int) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let pw = props[kCGImagePropertyPixelWidth] as? Int, let ph = props[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(maxSide, max(pw, ph)),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        self.init(cgImage: cg)
    }

    /// Opens a JPEG/HEIC/PNG photo, or develops a RAW file with iOS's own RAW decoder only, scaled down so the long
    /// side is at most maxSide. A RAW file iOS cannot develop gives nil (no preview JPEG fallback, no own decoder).
    static func open(data: Data, maxSide: Int) -> PixelImage? {
        if let type = rawType(of: data) { return develop(raw: data, typeIdentifier: type, maxSide: maxSide) }
        return PixelImage(data: data, maxSide: maxSide)
    }

    /// The file's type identifier when it is a RAW format, else nil.
    private static func rawType(of data: Data) -> String? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let id = CGImageSourceGetType(src) as String?,
              let type = UTType(id), type.conforms(to: .rawImage) else { return nil }
        return id
    }

    private static let ciContext = CIContext(options: [.cacheIntermediates: false])

    /// iOS's RAW decoder (CIRAWFilter) with its own defaults, which include its noise reduction. It ignores the
    /// camera's picture style, so every file is developed the same way.
    private static func develop(raw data: Data, typeIdentifier: String, maxSide: Int) -> PixelImage? {
        autoreleasepool {
            guard let filter = CIRAWFilter(imageData: data, identifierHint: typeIdentifier) else { return nil }
            let native = filter.nativeSize
            let longSide = max(native.width, native.height)
            if longSide > 0 { filter.scaleFactor = Float(min(1, Double(maxSide) / Double(longSide))) }
            guard let out = filter.outputImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let cg = ciContext.createCGImage(out, from: out.extent, format: .RGBA8, colorSpace: space)
            else { return nil }
            return PixelImage(cgImage: cg)
        }
    }

    /// The pixels scaled down so the long side is at most maxSide (the same size if already smaller).
    func scaled(maxSide: Int) -> PixelImage {
        let k = min(1, Double(maxSide) / Double(max(width, height)))
        if k >= 1 { return self }
        let w = max(1, Int((Double(width) * k).rounded())), h = max(1, Int((Double(height) * k).rounded()))
        guard let cg = cgImage(), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return self }
        var data = [UInt8](repeating: 255, count: w * h * 4)
        let ok = data.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? PixelImage(width: w, height: h, rgba: data) : self
    }

    init?(cgImage cg: CGImage) {
        let w = cg.width, h = cg.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ok = data.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        // photos are opaque; make sure of it
        var p = 3
        while p < data.count { data[p] = 255; p += 4 }
        self.init(width: w, height: h, rgba: data)
    }

    func cgImage() -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    func uiImage() -> UIImage? {
        cgImage().map { UIImage(cgImage: $0) }
    }

    /// A JPEG file (quality 0...1) of the pixels, in sRGB.
    func jpegData(quality: Double) -> Data? {
        guard let cg = cgImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    /// Sky, foliage, skin, a 24-patch chart, grey ramp and hue sweep (the web page's chart()): shown in the thumbnails
    /// before a photo is opened.
    static func chart() -> PixelImage {
        let w = 240, h = 160
        var px = [UInt8](repeating: 255, count: w * h * 4)
        func fill(_ x0: Int, _ y0: Int, _ rw: Int, _ rh: Int, _ r: Int, _ g: Int, _ b: Int) {
            for y in y0..<min(h, y0 + rh) {
                for x in x0..<min(w, x0 + rw) {
                    let p = (y * w + x) * 4
                    px[p] = UInt8(r); px[p + 1] = UInt8(g); px[p + 2] = UInt8(b)
                }
            }
        }
        for y in 0..<45 {   // sky: a vertical gradient
            let t = (Double(y) + 0.5) / 45
            fill(0, y, w, 1, Int((70 + 110 * t).rounded()), Int((130 + 75 * t).rounded()), Int((200 + 35 * t).rounded()))
        }
        for y in 8...32 {   // sun
            for x in 193...217 where (x - 205) * (x - 205) + (y - 20) * (y - 20) <= 144 { fill(x, y, 1, 1, 250, 236, 200) }
        }
        let leaf = [(58, 92, 40), (86, 120, 52), (120, 150, 70), (40, 66, 30)]
        let skin = [(255, 224, 196), (234, 192, 160), (198, 150, 116), (141, 98, 70)]
        for i in 0..<4 {
            fill(i * 30, 45, 30, 25, leaf[i].0, leaf[i].1, leaf[i].2)
            fill(120 + i * 30, 45, 30, 25, skin[i].0, skin[i].1, skin[i].2)
        }
        let cc: [(Int, Int, Int)] = [(115, 82, 68), (194, 150, 130), (98, 122, 157), (87, 108, 67), (133, 128, 177), (103, 189, 170),
            (214, 126, 44), (80, 91, 166), (193, 90, 99), (94, 60, 108), (157, 188, 64), (224, 163, 46), (56, 61, 150), (70, 148, 73),
            (175, 54, 60), (231, 199, 31), (187, 86, 149), (8, 133, 161), (243, 243, 242), (200, 200, 200), (160, 160, 160),
            (122, 122, 121), (85, 85, 85), (52, 52, 52)]
        for i in 0..<24 { fill((i % 12) * 20, 70 + (i / 12) * 20, 20, 20, cc[i].0, cc[i].1, cc[i].2) }
        for x in 0..<w {
            let v = Int((Double(x) * 255 / Double(w - 1)).rounded())
            fill(x, 110, 1, 20, v, v, v)
            let c = hsl(Double(x) / Double(w) * 360, 0.75, 0.55)
            fill(x, 130, 1, 30, c.0, c.1, c.2)
        }
        return PixelImage(width: w, height: h, rgba: px)
    }

    private static func hsl(_ h: Double, _ s: Double, _ l: Double) -> (Int, Int, Int) {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = h / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        var (r, g, b) = (0.0, 0.0, 0.0)
        switch Int(hp) {
        case 0: (r, g, b) = (c, x, 0)
        case 1: (r, g, b) = (x, c, 0)
        case 2: (r, g, b) = (0, c, x)
        case 3: (r, g, b) = (0, x, c)
        case 4: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        let m = l - c / 2
        return (Int(((r + m) * 255).rounded()), Int(((g + m) * 255).rounded()), Int(((b + m) * 255).rounded()))
    }
}
