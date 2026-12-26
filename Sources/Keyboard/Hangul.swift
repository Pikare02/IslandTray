import Foundation

/// Composes Hangul from a list of pressed jamo keys.
/// The whole run is re-rendered from `keys` on every change, so backspace and
/// consonant cycling are just edits to the key list.
// ponytail: keys grow until the run is committed (space, punctuation, cursor move);
// trim finished syllables if very long unbroken runs ever get slow.
struct HangulComposer {
    static let dot: Character = "ㆍ"
    static let doubleDot: Character = "‥"

    static let consonants = Set("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    static let vowels = Set("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣㆍ")

    private static let cho = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    private static let jung = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    // Finals in Unicode order, written as the key sequence that produces them.
    private static let jong = ["", "ㄱ", "ㄲ", "ㄱㅅ", "ㄴ", "ㄴㅈ", "ㄴㅎ", "ㄷ", "ㄹ", "ㄹㄱ", "ㄹㅁ", "ㄹㅂ", "ㄹㅅ",
                               "ㄹㅌ", "ㄹㅍ", "ㄹㅎ", "ㅁ", "ㅂ", "ㅂㅅ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]

    // (current vowel, incoming key) -> combined vowel. Cheonjiin rules plus standard compounds.
    private static let combos: [String: Character] = [
        "ㅣㆍ": "ㅏ", "ㅏㆍ": "ㅑ", "ㅓㆍ": "ㅕ", "ㅗㆍ": "ㅛ", "ㆍㆍ": doubleDot, "ㆍㅣ": "ㅓ", "‥ㅣ": "ㅕ",
        "ㆍㅡ": "ㅗ", "‥ㅡ": "ㅛ", "ㅡㆍ": "ㅜ", "ㅜㆍ": "ㅠ", "ㅡㅣ": "ㅢ",
        "ㅏㅣ": "ㅐ", "ㅑㅣ": "ㅒ", "ㅓㅣ": "ㅔ", "ㅕㅣ": "ㅖ",
        "ㅐㆍ": "ㅒ", "ㅔㆍ": "ㅖ",   // a dot after the finished vowel adds the stroke, like ㅏㆍ and ㅓㆍ
        "ㅗㅣ": "ㅚ", "ㅚㆍ": "ㅘ", "ㅘㅣ": "ㅙ", "ㅜㅣ": "ㅟ", "ㅠㅣ": "ㅝ", "ㅝㅣ": "ㅞ",
        "ㅗㅏ": "ㅘ", "ㅗㅐ": "ㅙ", "ㅜㅓ": "ㅝ", "ㅜㅔ": "ㅞ",
    ]

    /// 두벌식 joins only the standard compounds: cheonjiin's stroke rules would turn ㅏㅣ into ㅐ.
    private static let twoSetCombos = combos.filter { ["ㅗㅏ", "ㅗㅐ", "ㅗㅣ", "ㅜㅓ", "ㅜㅔ", "ㅜㅣ", "ㅡㅣ"].contains($0.key) }

    private static let cycles = ["ㄱㅋㄲ", "ㄷㅌㄸ", "ㅂㅍㅃ", "ㅈㅊㅉ", "ㅅㅎㅆ", "ㄴㄹ", "ㅇㅁ"].map(Array.init)

    private(set) var keys: [Character] = []
    var twoSet = false

    var isEmpty: Bool { keys.isEmpty }
    var text: String { Self.render(keys, twoSet: twoSet) }
    /// True when the last pressed key is a consonant the arrow key can cycle
    /// (`tenseOnly`: one that has a tense form).
    func canCycle(tenseOnly: Bool = false) -> Bool {
        guard let last = keys.last, let group = Self.cycles.first(where: { $0.contains(last) }) else { return false }
        return !tenseOnly || group.count > 2
    }

    static func isJamo(_ c: Character) -> Bool { consonants.contains(c) || vowels.contains(c) }

    mutating func input(_ key: Character) { keys.append(key) }
    mutating func deleteLast() { if !keys.isEmpty { keys.removeLast() } }
    mutating func reset() { keys.removeAll() }

    /// ㄱ -> ㅋ -> ㄲ -> ㄱ on the last consonant. `tenseOnly`: ㄱ or ㅋ -> ㄲ -> ㄱ.
    mutating func cycleLast(tenseOnly: Bool = false) {
        guard canCycle(tenseOnly: tenseOnly), let last = keys.last, let group = Self.cycles.first(where: { $0.contains(last) }) else { return }
        keys[keys.count - 1] = tenseOnly ? (last == group[2] ? group[0] : group[2]) : group[(group.firstIndex(of: last)! + 1) % group.count]
    }

    static func render(_ keys: [Character], twoSet: Bool = false) -> String {
        let combos = twoSet ? twoSetCombos : Self.combos
        var out = ""
        var c: Character?, v: Character?, f: [Character] = []

        func flush() {
            if let cc = c, let vv = v, let ci = cho.firstIndex(of: cc), let vi = jung.firstIndex(of: vv) {
                let ji = jong.firstIndex(of: String(f)) ?? 0
                out.unicodeScalars.append(UnicodeScalar(0xAC00 + (ci * 21 + vi) * 28 + ji)!)
            } else {
                if let cc = c { out.append(cc) }
                if let vv = v { out.append(vv) }
            }
            c = nil; v = nil; f = []
        }

        for k in keys {
            if consonants.contains(k) {
                if c != nil, let vv = v, jung.contains(vv) {
                    if f.isEmpty, jong.contains(String(k)) { f = [k]; continue }
                    if f.count == 1, jong.contains(String(f + [k])) { f.append(k); continue }
                }
                if c == nil && v == nil { c = k; continue }
                flush(); c = k
            } else {
                if !f.isEmpty {
                    // The last final moves over to start the next syllable.
                    let moved = f.removeLast()
                    flush(); c = moved; v = k
                } else if let vv = v {
                    if let combined = combos[String([vv, k])] { v = combined } else { flush(); v = k }
                } else {
                    v = k
                }
            }
        }
        flush()
        return out
    }
}
