import XCTest
@testable import IslandTray

final class SwipeTests: XCTestCase {
    /// The 두벌식 rows as the keyboard lays them out, one unit per key.
    private var centers: [Character: CGPoint] {
        var out: [Character: CGPoint] = [:]
        for (row, (keys, x)) in [("ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", 0.5), ("ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", 1.0), ("ㅋㅌㅊㅍㅠㅜㅡ", 2.0)].enumerated() {
            for (i, key) in keys.enumerated() { out[key] = CGPoint(x: (x + Double(i)) * 40, y: Double(row) * 54) }
        }
        return out
    }

    func testKeysFoldTenseAndCompoundJamo() {
        XCTAssertEqual(Swipe.keys("안녕"), Array("ㅇㅏㄴㅕㅇ"))        // ㄴㄴ is one key
        XCTAssertEqual(Swipe.keys("꽈"), Array("ㄱㅗㅏ"))
        XCTAssertEqual(Swipe.keys("값"), Array("ㄱㅏㅂㅅ"))
        XCTAssertNil(Swipe.keys("abc"))
    }

    func testNextKeysAreWhatTheStartedWordsGoOnWith() {
        let words = ["안녕", "안전", "사람"].compactMap(Swipe.jamo)
        XCTAssertEqual(Swipe.nextKeys(after: "안", in: words), ["ㄴ", "ㅈ"])
        XCTAssertEqual(Swipe.nextKeys(after: "안ㄴ", in: words), ["ㅕ"])
        XCTAssertTrue(Swipe.nextKeys(after: "", in: words).isEmpty)
    }

    func testAPathThroughAWordsKeysFindsThatWord() {
        let words = Dictionary(uniqueKeysWithValues: Swipe.common.map { ($0, 0.0) }.uniqued())
        for word in ["안녕하세요", "감사합니다", "그리고", "사람", "오늘"] {
            // A sloppy finger: every key missed by a third of a key.
            let path = Swipe.keys(word)!.enumerated().map { i, key in
                CGPoint(x: centers[key]!.x + (i % 2 == 0 ? 13 : -13), y: centers[key]!.y + 10)
            }
            XCTAssertEqual(Swipe.decode(path, centers: centers, unit: 40, words: words).first, word)
        }
    }
}

private extension Array where Element == (String, Double) {
    func uniqued() -> [(String, Double)] {
        var seen = Set<String>()
        return filter { seen.insert($0.0).inserted }
    }
}
