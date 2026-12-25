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

        let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        let full = try XCTUnwrap(KeyboardClipboard.png(of: source, atMost: .max))
        XCTAssertEqual(Array(full.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        XCTAssertEqual(UIImage(data: full)?.size.width, 3000)

        // Under a cap the full-size PNG cannot meet, a smaller one goes over instead.
        let small = try XCTUnwrap(KeyboardClipboard.png(of: source, atMost: full.count - 1))
        XCTAssertLessThan(try XCTUnwrap(UIImage(data: small)).size.width, 3000)
        XCTAssertNil(KeyboardClipboard.png(of: source, atMost: 10))

        // On the clipboard board it is stored as that PNG; in the tray it stays the file it was.
        let store = TrayStore(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let onBoard = try store.add(copyingFrom: url, suggestedName: "a.jpg", uti: "public.jpeg", board: .clipboard)
        XCTAssertEqual([onBoard.name, onBoard.uti], ["a.png", "public.png"])
        XCTAssertEqual(Array(try Data(contentsOf: store.payloadURL(for: onBoard)).prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        XCTAssertEqual(try store.add(copyingFrom: url, suggestedName: "a.jpg", uti: "public.jpeg").uti, "public.jpeg")
    }

    func testDeletingACardOnTheKeyboardRemovesThatCardOnly() throws {
        let board = try XCTUnwrap(UIPasteboard(name: KeyboardClipboard.pasteboardName, create: true))
        let before = board.items
        defer { board.items = before }
        func item(_ id: String, _ extra: [String: Any]) throws -> [String: Any] {
            let meta = try JSONEncoder().encode(KeyboardClipboard.Meta(id: id, name: id, uti: "public.plain-text"))
            return extra.merging([KeyboardClipboard.metaType: meta]) { a, _ in a }
        }
        board.items = [
            try item("photo", [KeyboardClipboard.thumbType: Data([1, 2, 3])]),
            try item("address", [KeyboardClipboard.textType: Data("a".utf8)]),
            try item("king", [KeyboardClipboard.textType: Data("b".utf8)]),
            [KeyboardClipboard.settingsType: KeyboardClipboard.Settings().bytes],
        ]
        let photo = try XCTUnwrap(KeyboardClipboard.cards()?.first)
        XCTAssertEqual(photo.id, "photo")

        KeyboardClipboard.delete(photo)

        XCTAssertEqual(KeyboardClipboard.cards()?.map(\.id), ["address", "king"])
        XCTAssertEqual(KeyboardClipboard.cards()?.map(\.text), ["a", "b"])
        XCTAssertEqual(KeyboardClipboard.deleted, ["photo"])
        KeyboardClipboard.delete(try XCTUnwrap(KeyboardClipboard.cards()?.first))
        XCTAssertEqual(KeyboardClipboard.deleted, ["photo", "address"])
        XCTAssertEqual(KeyboardClipboard.cards()?.map(\.id), ["king"])
        XCTAssertEqual(KeyboardClipboard.settings.haptic, 3)
    }

    func testFormattedTextGoesToTheKeyboardAsItsWords() {
        let html = Data("<html><body><p>세종 <b>대왕</b></p></body></html>".utf8)
        XCTAssertEqual(KeyboardClipboard.plainText(html, type: .html)?.trimmingCharacters(in: .whitespacesAndNewlines), "세종 대왕")
        // Nothing that could fetch survives: no attributes, no scripts, no styles.
        let page = #"<p style="background:url(http://x/a)">글<img src="http://x/p.png"><script src="http://x/s.js">1</script><style>@import "http://x/c.css";</style></p>"#
        func inert(_ html: String) -> String { String(decoding: KeyboardClipboard.inert(html: Data(html.utf8)), as: UTF8.self) }
        XCTAssertEqual(inert(page), "<p>글</p>")
        // Left open, closed oddly, split by a comment, or a tag that is not on the list.
        XCTAssertEqual(inert(#"a<style>@import "http://x/c.css";"#), "a")
        XCTAssertEqual(inert(#"a<style>@import "http://x/c.css";</style x>b"#), "ab")
        XCTAssertEqual(inert(#"a<scr<!-- -->ipt src="http://x/s.js">b"#), "a")
        XCTAssertEqual(inert(#"<svg><image href="http://x/p.png"/></svg><link rel=stylesheet href=http://x/c.css>글"#), "글")
        XCTAssertEqual(inert("1 < 2 <img src=http://x/p.png"), "1 &lt; 2 &lt;img src=http://x/p.png")
        let rtf = Data(#"{\rtf1\ansi hello}"#.utf8)
        XCTAssertEqual(KeyboardClipboard.plainText(rtf, type: .rtf), "hello")
        XCTAssertEqual(KeyboardClipboard.plainText(rtf, type: .plainText), "hello")   // RTF source saved as .txt
        XCTAssertEqual(KeyboardClipboard.plainText(Data("그냥 글".utf8), type: .utf8PlainText), "그냥 글")
    }
}
