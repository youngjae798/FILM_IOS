import XCTest
@testable import FilmCore

/// Compares the Swift engine with the web page's own output (tools/make-golden.js runs app.js's paint() in node).
final class FilmCoreTests: XCTestCase {
    private struct Golden: Decodable {
        struct Case: Decodable { let kind: String; let index: Int; let name: String; let out: String }
        let width: Int
        let height: Int
        let src: String
        let cases: [Case]
    }

    func testLibraryCounts() throws {
        let cam = try FilmLibrary.loadCamera(), lut = try FilmLibrary.loadLut()
        XCTAssertEqual(cam.count, 238)
        XCTAssertEqual(lut.count, 32)
        XCTAssertEqual(try FilmLibrary.load().count, 270)
        XCTAssertTrue(lut.allSatisfy { $0.table8.count == $0.size * $0.size * $0.size * 3 })
    }

    func testCatalogOrder() throws {
        let entries = FilmCatalog.entries(from: try FilmLibrary.load())
        XCTAssertEqual(entries.count, 270)
        XCTAssertEqual(entries.map { $0.id }, Array(0..<270))
        XCTAssertEqual(entries.first?.brandKey, "LR_Leica")
        XCTAssertEqual(entries.first?.name, "M9 Standard")
        XCTAssertEqual(entries.filter { $0.group == .lightroom }.count, 32)
        let lr = FilmCatalog.brands(in: .lightroom, of: entries).map { $0.key }
        XCTAssertEqual(lr, ["LR_Leica", "LR_Ricoh", "LR_Fujifilm", "LR_Kodak"])
        // brands of the film group follow brandOrder, the others come after
        let keys = FilmCatalog.brands(in: .film, of: entries).map { $0.key }
        let listed = keys.compactMap { FilmCatalog.brandOrder.firstIndex(of: $0) }
        XCTAssertEqual(listed, listed.sorted())
        XCTAssertEqual(FilmCatalog.brands(in: .film, of: entries).reduce(0) { $0 + $1.count }, 238)
    }

    func testMatchesWebPage() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "golden", withExtension: "json"))
        let g = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: url))
        let src = [UInt8](try XCTUnwrap(Data(base64Encoded: g.src)))
        XCTAssertEqual(src.count, g.width * g.height * 4)
        let cam = try FilmLibrary.loadCamera(), lut = try FilmLibrary.loadLut()

        for c in g.cases {
            let want = [UInt8](try XCTUnwrap(Data(base64Encoded: c.out)))
            let got: [UInt8]
            if c.kind == "camera" {
                XCTAssertEqual(cam[c.index].name, c.name)
                got = FilmEngine.paint(src: src, width: g.width, film: .camera(cam[c.index]))
            } else {
                XCTAssertEqual(lut[c.index].name, c.name)
                got = FilmEngine.paint(src: src, width: g.width, film: .lut(lut[c.index]))
            }
            XCTAssertEqual(got.count, want.count, "\(c.name)")
            var maxDiff = 0, differing = 0
            for i in 0..<min(got.count, want.count) {
                let d = abs(Int(got[i]) - Int(want[i]))
                if d > 0 { differing += 1 }
                maxDiff = max(maxDiff, d)
            }
            if c.kind == "camera" {
                // FilmLook port: bit for bit
                XCTAssertEqual(maxDiff, 0, "\(c.name): \(differing) bytes differ")
            } else {
                // Lightroom looks: pow() may differ in the last bit between JavaScript and libm, so one level at most
                XCTAssertLessThanOrEqual(maxDiff, 1, "\(c.name): \(differing) bytes differ")
                print("lut \(c.name): max diff \(maxDiff), \(differing) of \(got.count) bytes differ")
            }
        }
    }
}
