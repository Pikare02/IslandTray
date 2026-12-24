import XCTest
@testable import IslandTray

final class KeyboardClipboardTests: XCTestCase {
    func testAPhotoIsHandedOverAsPNGAndShrunkToFit() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 2000), format: .init(for: .init(displayScale: 1)))
            .image { ctx in
                // Noise, so the PNG is as large as a real photo's.
                for _ in 0..<4000 {
                    UIColor(hue: .random(in: 0...1), saturation: 1, brightness: 1, alpha: 1).setFill()
                    ctx.fill(CGRect(x: .random(in: 0..<3000), y: .random(in: 0..<2000), width: 40, height: 40))
                }
            }
        try XCTUnwrap(photo.jpegData(compressionQuality: 0.9)).write(to: url)

        let full = try XCTUnwrap(KeyboardClipboard.png(of: url, atMost: .max))
        XCTAssertEqual(Array(full.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        XCTAssertEqual(UIImage(data: full)?.size.width, 3000)

        // Under a cap the full-size PNG cannot meet, a smaller one goes over instead.
        let small = try XCTUnwrap(KeyboardClipboard.png(of: url, atMost: full.count - 1))
        XCTAssertLessThan(try XCTUnwrap(UIImage(data: small)).size.width, 3000)
        XCTAssertNil(KeyboardClipboard.png(of: url, atMost: 10))
    }
}
