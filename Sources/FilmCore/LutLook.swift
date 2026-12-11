import Foundation

/// Lightroom looks: a port of the web page's applyLut()/lutRows() (8-bit table, pure gamma 1.8, trilinear lookup,
/// noise guard) at 100% strength. The app has no strength slider, Lightroom panel or tone curve, so none of those are ported.
/// There is no bit-exact reference: the web page uses Math.pow, this uses libm pow, so a result may differ by one level.
public enum LutLook {
    static let guardR = 12        // smoothing reach, pixels
    static let guardSigma = 5.0   // 8-bit difference at which a neighbour's weight falls to 1/e
    static let guardGain = 1.0    // largest table response to a pixel's difference from the smoothed copy
    static let guardStrip = 64    // rows per pass; guardR more above and below are read
    static let lutN = 65536       // 1D lookups are indexed by value * lutN, rounded

    // linear sRGB (Bradford-adapted to D50) and linear ProPhoto RGB to XYZ D50
    private static let srgbXYZ: [Double] = [0.4360747, 0.3850649, 0.1430804, 0.2225045, 0.7168786, 0.0606169, 0.0139322, 0.0971045, 0.7141733]
    private static let proXYZ: [Double] = [0.7976749, 0.1351917, 0.0313534, 0.2880402, 0.7118741, 0.0000857, 0, 0, 0.8252100]

    private static func mul3(_ a: [Double], _ b: [Double]) -> [Double] {
        var o = [Double]()
        for i in 0..<3 {
            for j in 0..<3 { o.append(a[i * 3] * b[j] + a[i * 3 + 1] * b[3 + j] + a[i * 3 + 2] * b[6 + j]) }
        }
        return o
    }

    private static func inv3(_ m: [Double]) -> [Double] {
        let a = m[4] * m[8] - m[5] * m[7], b = m[5] * m[6] - m[3] * m[8], c = m[3] * m[7] - m[4] * m[6]
        let det = m[0] * a + m[1] * b + m[2] * c
        let v = [a, m[2] * m[7] - m[1] * m[8], m[1] * m[5] - m[2] * m[4],
                 b, m[0] * m[8] - m[2] * m[6], m[2] * m[3] - m[0] * m[5],
                 c, m[1] * m[6] - m[0] * m[7], m[0] * m[4] - m[1] * m[3]]
        return v.map { $0 / det }
    }

    static let toPro: [Double] = mul3(inv3(proXYZ), srgbXYZ)
    static let toSrgb: [Double] = mul3(inv3(srgbXYZ), proXYZ)

    // 1D tables, made once and kept for the life of the process (read-only afterwards)
    private static func table<T>(_ count: Int, _ fill: (Int) -> T) -> UnsafeMutablePointer<T> {
        let p = UnsafeMutablePointer<T>.allocate(capacity: count)
        for i in 0..<count { (p + i).initialize(to: fill(i)) }
        return p
    }
    /// 8-bit sRGB value to linear
    static let lin8: UnsafeMutablePointer<Double> = table(256) { i in
        let v = Double(i) / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    /// x^(1/1.8) and x^1.8 over 0...1 in lutN steps
    static let toGamma: UnsafeMutablePointer<Double> = table(lutN + 1) { i in pow(Double(i) / Double(lutN), 1 / 1.8) }
    static let fromGamma: UnsafeMutablePointer<Double> = table(lutN + 1) { i in pow(Double(i) / Double(lutN), 1.8) }
    /// linear 0...1 to an 8-bit sRGB value
    static let toSrgb8: UnsafeMutablePointer<UInt8> = table(lutN + 1) { i in
        let x = Double(i) / Double(lutN)
        let e = 255 * (x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055)
        return UInt8(max(0, min(255, (e + 0.5).rounded(.down))))
    }
    /// weight of a neighbour by its largest 8-bit channel difference
    static let guardW: UnsafeMutablePointer<Double> = table(256) { i in
        Double(i) > 3 * guardSigma ? 0 : exp(-(Double(i) / guardSigma) * (Double(i) / guardSigma))
    }

    @inline(__always) private static func clamp01(_ v: Double) -> Double { v < 0 ? 0 : v > 1 ? 1 : v }

    /// out[o...o+2] = the table at (r, g, b) in its own space, by trilinear interpolation between the 8 grid points around it.
    @inline(__always)
    private static func lookup(_ T: UnsafePointer<Float>, _ d: Int, _ r: Double, _ g: Double, _ b: Double,
                               _ out: UnsafeMutablePointer<Double>, _ o: Int) {
        let n1 = d - 1, sr = d * d * 3, sg = d * 3
        let x = r * Double(n1), y = g * Double(n1), z = b * Double(n1)
        let i = x < Double(n1) ? Int(x) : n1 - 1
        let j = y < Double(n1) ? Int(y) : n1 - 1
        let k = z < Double(n1) ? Int(z) : n1 - 1
        let fx = x - Double(i), fy = y - Double(j), fz = z - Double(k)
        let ex = 1 - fx, ey = 1 - fy, ez = 1 - fz
        let w000 = ex * ey * ez, w001 = ex * ey * fz, w010 = ex * fy * ez, w011 = ex * fy * fz
        let w100 = fx * ey * ez, w101 = fx * ey * fz, w110 = fx * fy * ez, w111 = fx * fy * fz
        let c000 = i * sr + j * sg + k * 3, c010 = c000 + sg, c100 = c000 + sr, c110 = c100 + sg
        for ch in 0..<3 {
            var v = w000 * Double(T[c000 + ch]) + w001 * Double(T[c000 + 3 + ch])
            v += w010 * Double(T[c010 + ch]) + w011 * Double(T[c010 + 3 + ch])
            v += w100 * Double(T[c100 + ch]) + w101 * Double(T[c100 + 3 + ch])
            v += w110 * Double(T[c110 + ch]) + w111 * Double(T[c110 + 3 + ch])
            out[o + ch] = v
        }
    }

    /// Applies the look to RGBA bytes `width` pixels wide and returns the new bytes (alpha 255), at 100% strength.
    /// Strips of 64 rows are independent and run on all cores; the result does not depend on that.
    public static func apply(src: [UInt8], width w: Int, film: LutFilm) -> [UInt8] {
        let h = src.count / 4 / w
        var dst = [UInt8](repeating: 0, count: src.count)
        let a = 1.0   // the web page's strength 100%; kept in the blend so the result stays the same
        let strips = (h + guardStrip - 1) / guardStrip
        src.withUnsafeBufferPointer { s in
            dst.withUnsafeMutableBufferPointer { d in
                film.table8.withUnsafeBufferPointer { t in
                    let sp = s.baseAddress!, dp = d.baseAddress!, tp = t.baseAddress!
                    DispatchQueue.concurrentPerform(iterations: strips) { n in
                        let s0 = n * guardStrip
                        rows(sp, dp, w, h, s0, min(h, s0 + guardStrip), tp, film.size, a)
                    }
                }
            }
        }
        return dst
    }

    /// One strip of rows s0..<s1 (the web page's lutRows for one strip): the photo is moved into the table's space,
    /// a smoothed copy is made (edge-aware, along rows then columns), and the table is read at both.
    private static func rows(_ src: UnsafePointer<UInt8>, _ dst: UnsafeMutablePointer<UInt8>, _ w: Int, _ h: Int,
                             _ s0: Int, _ s1: Int, _ T: UnsafePointer<Float>, _ d: Int, _ a: Double) {
        let R = guardR
        let M = toPro, N = toSrgb
        let L = lin8, G = toGamma, F = fromGamma, S = toSrgb8, GW = guardW
        let top = max(0, s0 - R), end = min(h, s1 + R)
        let nrows = end - top
        let P = UnsafeMutablePointer<Double>.allocate(capacity: nrows * w * 3)
        let H = UnsafeMutablePointer<Double>.allocate(capacity: nrows * w * 3)
        let out = UnsafeMutablePointer<Double>.allocate(capacity: 6)
        defer { P.deallocate(); H.deallocate(); out.deallocate() }
        let n = Double(lutN)

        // the photo in the table's space, for the strip and its margins
        for y in top..<end {
            for x in 0..<w {
                let p = (y * w + x) * 4, q = ((y - top) * w + x) * 3
                let lr = L[Int(src[p])], lg = L[Int(src[p + 1])], lb = L[Int(src[p + 2])]
                P[q] = G[Int(clamp01(M[0] * lr + M[1] * lg + M[2] * lb) * n + 0.5)]
                P[q + 1] = G[Int(clamp01(M[3] * lr + M[4] * lg + M[5] * lb) * n + 0.5)]
                P[q + 2] = G[Int(clamp01(M[6] * lr + M[7] * lg + M[8] * lb) * n + 0.5)]
            }
        }
        // largest 8-bit channel difference between pixels at byte offsets e and c
        @inline(__always) func diff(_ e: Int, _ c: Int) -> Int {
            var dr = Int(src[e]) - Int(src[c]), dg = Int(src[e + 1]) - Int(src[c + 1]), db = Int(src[e + 2]) - Int(src[c + 2])
            if dr < 0 { dr = -dr }
            if dg < 0 { dg = -dg }
            if db < 0 { db = -db }
            return dr > dg ? (dr > db ? dr : db) : (dg > db ? dg : db)
        }
        // smoothed copy, along rows (strip and margins) into H
        for y in top..<end {
            for x in 0..<w {
                let cc = y * w + x, c4 = cc * 4, rel = (y - top) * w + x
                var sw = 0.0, v0 = 0.0, v1 = 0.0, v2 = 0.0
                let k0 = x < R ? -x : -R, k1 = x + R < w ? R : w - 1 - x
                for k in k0...k1 {
                    let wt = GW[diff((cc + k) * 4, c4)]
                    let f = (rel + k) * 3
                    sw += wt; v0 += wt * P[f]; v1 += wt * P[f + 1]; v2 += wt * P[f + 2]
                }
                H[rel * 3] = v0 / sw; H[rel * 3 + 1] = v1 / sw; H[rel * 3 + 2] = v2 / sw
            }
        }
        // then along columns for the strip's own rows, and the look
        for y in s0..<s1 {
            let j0 = y - top < R ? top - y : -R, j1 = y + R < end ? R : end - 1 - y
            for x in 0..<w {
                let cc = y * w + x, c4 = cc * 4, rel = (y - top) * w + x
                var sw = 0.0, v0 = 0.0, v1 = 0.0, v2 = 0.0
                for k in j0...j1 {
                    let wt = GW[diff((cc + k * w) * 4, c4)]
                    let f = (rel + k * w) * 3
                    sw += wt; v0 += wt * H[f]; v1 += wt * H[f + 1]; v2 += wt * H[f + 2]
                }
                v0 /= sw; v1 /= sw; v2 /= sw
                var r = P[rel * 3], g = P[rel * 3 + 1], b = P[rel * 3 + 2]
                lookup(T, d, r, g, b, out, 0)
                lookup(T, d, v0, v1, v2, out, 3)
                // the table's answer to the pixel's difference from the smoothed copy, scaled down where it is too large
                let vr = out[0] - out[3], vg = out[1] - out[4], vb = out[2] - out[5]
                let ur = r - v0, ug = g - v1, ub = b - v2
                let mu = max(abs(ur), abs(ug), abs(ub)) * guardGain
                let mv = max(abs(vr), abs(vg), abs(vb))
                var or = out[0], og = out[1], ob = out[2]
                if mv > mu {
                    let z = mu / mv
                    or = out[3] + vr * z; og = out[4] + vg * z; ob = out[5] + vb * z
                }
                // strength blends in the table's space; the result is clipped to it, then decoded
                r = F[Int(clamp01(r + a * (or - r)) * n + 0.5)]
                g = F[Int(clamp01(g + a * (og - g)) * n + 0.5)]
                b = F[Int(clamp01(b + a * (ob - b)) * n + 0.5)]
                let p = cc * 4
                dst[p] = S[Int(clamp01(N[0] * r + N[1] * g + N[2] * b) * n + 0.5)]
                dst[p + 1] = S[Int(clamp01(N[3] * r + N[4] * g + N[5] * b) * n + 0.5)]
                dst[p + 2] = S[Int(clamp01(N[6] * r + N[7] * g + N[8] * b) * n + 0.5)]
                dst[p + 3] = 255
            }
        }
    }
}

/// Applies any film to RGBA bytes: the camera-app curve and matrix, or a Lightroom table (as paint() on the web page).
public enum FilmEngine {
    public static func paint(src: [UInt8], width: Int, film: Film) -> [UInt8] {
        switch film {
        case .camera(let f):
            return CameraLook.apply(src: src, tables: CameraLook.tables(film: f))
        case .lut(let f):
            return LutLook.apply(src: src, width: width, film: f)
        }
    }
}
