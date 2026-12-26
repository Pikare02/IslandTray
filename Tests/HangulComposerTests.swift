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
        XCTAssertFalse(c.canCycle())
    }

    func testTwoSetJoinsOnlyStandardCompounds() {
        for (keys, want) in [("ㅇㅗㅏ", "와"), ("ㅇㅜㅔ", "웨"), ("ㅇㅡㅣ", "의"), ("ㅇㅏㅣ", "아ㅣ"), ("ㅇㅠㅣ", "유ㅣ"),
                             ("ㄲㅏㄱㄱ", "깍ㄱ"), ("ㄷㅏㄹㄱㅏ", "달가"), ("ㅇㅣㅆㅇㅓ", "있어")] {
            XCTAssertEqual(HangulComposer.render(Array(keys), twoSet: true), want, keys)
        }
    }

    func testTenseOnlyButtonSkipsTheAspirate() {
        var c = HangulComposer()
        c.input("ㄱ")
        c.cycleLast(tenseOnly: true); XCTAssertEqual(c.text, "ㄲ")
        c.cycleLast(tenseOnly: true); XCTAssertEqual(c.text, "ㄱ")
        c.reset(); c.input("ㅋ")
        c.cycleLast(tenseOnly: true); XCTAssertEqual(c.text, "ㄲ")
        c.reset(); c.input("ㄴ")
        XCTAssertFalse(c.canCycle(tenseOnly: true))
        XCTAssertTrue(c.canCycle())
    }
}
