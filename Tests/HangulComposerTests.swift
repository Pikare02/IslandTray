import XCTest

/// The flick keyboard's composer (compiled into the test bundle; see project.yml).
final class HangulComposerTests: XCTestCase {
    func testRendersPressedJamo() {
        let cases = [
            ("ㄱㄱㄱㄱ", "ㄱㄱㄱㄱ"),          // flick-only: repeated taps never cycle
            ("ㅎㅏㄴㄱㅡㄹ", "한글"),
            ("ㄱㅣㆍ", "가"), ("ㄱㅣㆍㆍ", "갸"), ("ㄱㆍㅡㅣㆍㅣ", "괘"), ("ㅇㅡㆍㆍㅣ", "워"),   // cheonjiin
            ("ㄱㅗㅏ", "과"), ("ㄷㅏㄹㄱ", "닭"), ("ㄷㅏㄹㄱㅣ", "달기"), ("ㅇㅏㅇㅣ", "아이"),
            ("ㄱㅏㅆㅓ", "가써"), ("ㅏㄱ", "ㅏㄱ"),
            ("ㅇㅔㆍ", "예"), ("ㅇㅐㆍ", "얘"), ("ㄱㅓㆍ", "겨"), ("ㄱㅗㆍ", "교"), ("ㄱㅜㆍ", "규"), ("ㄱㅚㆍ", "과"),
        ]
        for (keys, want) in cases {
            XCTAssertEqual(HangulComposer.render(Array(keys)), want, keys)
        }
    }

    func testCyclesAndDeletesTheLastConsonant() {
        var c = HangulComposer()
        "ㄷㅏㄹㄱ".forEach { c.input($0) }
        c.cycleLast(); XCTAssertEqual(c.text, "달ㅋ")
        c.cycleLast(); XCTAssertEqual(c.text, "달ㄲ")
        c.cycleLast(); XCTAssertEqual(c.text, "닭")
        c.deleteLast(); XCTAssertEqual(c.text, "달")
        c.input("ㅏ"); XCTAssertEqual(c.text, "다라")
        XCTAssertFalse(c.canCycle)
    }
}
