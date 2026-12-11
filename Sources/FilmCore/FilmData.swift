import Foundation

/// A film of the camera app: a tone curve and a 3x3 matrix (FilmLook).
public struct CameraFilm: Sendable {
    public let name: String
    public let brand: String      // "FILM_<brand>"
    public let kind: String
    public let curve: [UInt16]    // 1024 entries
    public let matrix: [Int]      // 3x3, x1024 (may be negative)
}

/// A Lightroom look: a size^3 RGB table in ProPhoto RGB (gamma 1.8), already rounded to 8 bits as 0...1 floats.
public struct LutFilm: Sendable {
    public let name: String
    public let brand: String      // "LR_<brand>"
    public let kind: String
    public let size: Int
    /// Entry ((r * size + g) * size + b) * 3 + channel, red changing slowest. Same rounding as the web page's lutOf().
    public let table8: [Float]
}

public enum Film: Sendable {
    case camera(CameraFilm)
    case lut(LutFilm)

    public var name: String {
        switch self { case .camera(let f): return f.name; case .lut(let f): return f.name }
    }
    public var brand: String {
        switch self { case .camera(let f): return f.brand; case .lut(let f): return f.brand }
    }
    public var kind: String {
        switch self { case .camera(let f): return f.kind; case .lut(let f): return f.kind }
    }
}

public enum FilmLibraryError: Error {
    case missingResource(String)
    case badData(String)
}

public enum FilmLibrary {
    private struct CameraDTO: Decodable { let n: String; let b: String; let k: String; let g: String; let m: [Int] }
    private struct LutDTO: Decodable { let n: String; let b: String; let k: String; let d: Int; let t: String }

    /// Camera-app films then Lightroom looks, in the order of the web page's FILMS list (238 + 32).
    public static func load() throws -> [Film] {
        try loadCamera().map { Film.camera($0) } + loadLut().map { Film.lut($0) }
    }

    public static func loadCamera() throws -> [CameraFilm] {
        let list = try JSONDecoder().decode([CameraDTO].self, from: resource("films"))
        return try list.map { f in
            guard let bin = Data(base64Encoded: f.g), bin.count == 2048, f.m.count == 9 else {
                throw FilmLibraryError.badData(f.n)
            }
            return CameraFilm(name: f.n, brand: f.b, kind: f.k, curve: u16le(bin), matrix: f.m)
        }
    }

    public static func loadLut() throws -> [LutFilm] {
        let list = try JSONDecoder().decode([LutDTO].self, from: resource("lr"))
        return try list.map { f in
            guard let bin = Data(base64Encoded: f.t), bin.count == f.d * f.d * f.d * 6 else {
                throw FilmLibraryError.badData(f.n)
            }
            // 16-bit table to 8 bits: floor((v * 255 + 32767) / 65535) / 255, kept as Float like the web page's Float32Array
            let raw = u16le(bin)
            var t = [Float](repeating: 0, count: raw.count)
            for i in 0..<raw.count {
                t[i] = Float(((Double(raw[i]) * 255 + 32767) / 65535).rounded(.down) / 255)
            }
            return LutFilm(name: f.n, brand: f.b, kind: f.k, size: f.d, table8: t)
        }
    }

    private static func resource(_ name: String) throws -> Data {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw FilmLibraryError.missingResource(name)
        }
        return try Data(contentsOf: url)
    }

    static func u16le(_ data: Data) -> [UInt16] {
        let n = data.count / 2
        var out = [UInt16](repeating: 0, count: n)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for i in 0..<n { out[i] = UInt16(raw[2 * i]) | (UInt16(raw[2 * i + 1]) << 8) }
        }
        return out
    }
}
