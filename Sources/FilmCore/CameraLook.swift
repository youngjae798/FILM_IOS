import Foundation

/// Camera-app films: a port of the web page's tables()/apply(), which port FilmLook.java. The result must stay
/// bit-for-bit the same: do not change the rounding, the shift or the integer tables.
public enum CameraLook {
    /// JS Math.round: halves go up (matters for the negative matrix entries).
    @inline(__always) private static func jsRound(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    /// Nine 256-entry tables: out = (sum of table[row * 3 + col][channel]) >> 14. The app has no strength setting, so the
    /// look is always at 100% (a = 1, which is what the web page computes at 100%).
    public static func tables(film: CameraFilm) -> [Int32] {
        let a = 1.0
        var curve = [Int32](repeating: 0, count: 256)
        for i in 0..<256 {
            let pos = Double(i) * 1023 / 255
            let k = min(Int(pos.rounded(.down)), 1022)
            let fr = pos - Double(k)
            let g = Double(film.curve[k]) * (1 - fr) + Double(film.curve[k + 1]) * fr
            let mixed = (1 - a) * pos + a * g
            curve[i] = Int32(jsRound(mixed / 1023 * 4080))
        }
        var t = [Int32](repeating: 0, count: 9 * 256)
        for j in 0..<9 {
            let id: Double = (j == 0 || j == 4 || j == 8) ? 1024 : 0
            let m = Int32(jsRound((1 - a) * id + a * Double(film.matrix[j])))
            let round: Int32 = j % 3 == 0 ? 8192 : 0
            for v in 0..<256 { t[j * 256 + v] = m * curve[v] + round }
        }
        return t
    }

    /// src and dst are RGBA bytes of the same length; alpha becomes 255. The result is clipped to 0...255.
    public static func apply(src: [UInt8], tables t: [Int32]) -> [UInt8] {
        var dst = [UInt8](repeating: 0, count: src.count)
        src.withUnsafeBufferPointer { s in
            dst.withUnsafeMutableBufferPointer { d in
                t.withUnsafeBufferPointer { t in
                    var p = 0
                    let n = s.count
                    while p < n {
                        let r = Int(s[p]), g = Int(s[p + 1]), b = Int(s[p + 2])
                        d[p] = clip((t[r] + t[256 + g] + t[512 + b]) >> 14)
                        d[p + 1] = clip((t[768 + r] + t[1024 + g] + t[1280 + b]) >> 14)
                        d[p + 2] = clip((t[1536 + r] + t[1792 + g] + t[2048 + b]) >> 14)
                        d[p + 3] = 255
                        p += 4
                    }
                }
            }
        }
        return dst
    }

    @inline(__always) private static func clip(_ v: Int32) -> UInt8 { v < 0 ? 0 : v > 255 ? 255 : UInt8(v) }
}
