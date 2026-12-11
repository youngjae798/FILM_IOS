import Foundation

/// The two lists of the screen: camera-app films and Lightroom looks (the web page's "FILM_" and "LR_" brand prefixes).
public enum FilmGroup: String, CaseIterable, Sendable {
    case film = "FILM"
    case lightroom = "LR"

    public var title: String { self == .film ? "필름" : "Lightroom" }
}

public struct FilmEntry: Identifiable, Sendable {
    public let id: Int          // position in FilmCatalog.entries()
    public let film: Film
    public var name: String { film.name }
    public var kind: String { film.kind }
    /// "LR_Leica" or "FILM_Kodak": brands of the two groups never mix, even when the names are the same
    public var brandKey: String { film.brand }
    /// "Leica", "Kodak": the brand without its group prefix
    public var brandName: String { FilmCatalog.brandName(film.brand) }
    public var group: FilmGroup { film.brand.hasPrefix("LR_") ? .lightroom : .film }
}

public struct BrandChip: Identifiable, Sendable {
    public let key: String      // full brand key
    public let name: String
    public let count: Int
    public var id: String { key }
}

public enum FilmCatalog {
    /// Brands listed here come first, in this order; the rest keep their data order (as BRAND_ORDER in the web page's app.js).
    public static let brandOrder = ["LR_Leica", "LR_Ricoh", "LR_Fujifilm", "LR_Kodak",
                                    "FILM_Cine", "FILM_Moods", "FILM_Agfa", "FILM_Polaroid", "FILM_Rollei", "FILM_More film",
                                    "FILM_Ilford", "FILM_Spektrafilm", "FILM_Kodak", "FILM_Fujifilm"]

    public static func brandName(_ key: String) -> String {
        if let i = key.firstIndex(of: "_") { return String(key[key.index(after: i)...]) }
        return key
    }

    /// Every film (camera-app films, then Lightroom looks, as FilmLibrary.load()) grouped by brand in brandOrder;
    /// the order inside a brand is the data order.
    public static func entries(from films: [Film]) -> [FilmEntry] {
        var seen = [String]()
        for f in films where !seen.contains(f.brand) { seen.append(f.brand) }
        let first = brandOrder.filter { seen.contains($0) }
        let rest = seen.filter { !brandOrder.contains($0) }
        var out = [FilmEntry]()
        for b in first + rest {
            for f in films where f.brand == b { out.append(FilmEntry(id: out.count, film: f)) }
        }
        return out
    }

    /// The brand chips of a group, in list order.
    public static func brands(in group: FilmGroup, of entries: [FilmEntry]) -> [BrandChip] {
        var chips = [BrandChip]()
        for e in entries where e.group == group {
            if let i = chips.firstIndex(where: { $0.key == e.brandKey }) {
                chips[i] = BrandChip(key: chips[i].key, name: chips[i].name, count: chips[i].count + 1)
            } else {
                chips.append(BrandChip(key: e.brandKey, name: e.brandName, count: 1))
            }
        }
        return chips
    }
}
