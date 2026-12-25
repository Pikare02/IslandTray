import Foundation

enum Mode { case hangul, english, number }
enum Dir { case east, west, south, north }

enum KeyKind {
    /// `cycles`: repeated taps step through `taps` (stock multi-tap). Hangul keys never cycle.
    case text(taps: [String], cycles: Bool)
    case arrow, backspace, space, enter, clipboard, shift
    case mode(Mode)
}

struct KeySpec {
    var label = ""
    var sub: String?               // small second line (symbols on digit keys)
    var symbol: String?            // SF Symbol name, shown instead of label
    var kind: KeyKind
    var flicks: [Dir: String] = [:]
    var isFunction = false
    var col = 0, row = 0, rowSpan = 1
}

enum Layout {
    static func keys(for mode: Mode, shifted: Bool = false) -> [KeySpec] {
        let side: [KeySpec] = [
            KeySpec(label: "#123", kind: .mode(.number), isFunction: true, col: 0, row: 0),
            KeySpec(label: "ABC", kind: .mode(.english), isFunction: true, col: 0, row: 1),
            KeySpec(label: "한글", kind: .mode(.hangul), isFunction: true, col: 0, row: 2),
            KeySpec(label: "", symbol: "clipboard", kind: .clipboard, flicks: [.north: "gearshape"], isFunction: true, col: 0, row: 3),
            KeySpec(symbol: "delete.backward", kind: .backspace, isFunction: true, col: 4, row: 0),
            KeySpec(symbol: "return", kind: .enter, isFunction: true, col: 4, row: 2, rowSpan: 2),
            KeySpec(label: "띄어쓰기", kind: .space, isFunction: true, col: 4, row: 1),
        ]
        // Same key in every mode, labelled like the Japanese flick keyboard's face-mark key: cycles the last consonant, else emoticons; flicks ) ( and hanja.
        let arrow = KeySpec(label: "^_^", kind: .arrow, flicks: [.east: ")", .west: "(", .north: "漢字"])
        let punctuation = flickKey(",.?!", [",", ".", "?", "!"])
        var center: [KeySpec]
        switch mode {
        case .hangul:
            center = [
                jamo("ㅣ", [.east: "ㅏ", .west: "ㅓ", .south: "ㅑ", .north: "ㅕ"]),
                jamo("ㆍ", [.east: "~"]),
                jamo("ㅡ", [.east: "ㅛ", .west: "ㅠ", .south: "ㅜ", .north: "ㅗ"]),
                consonant("ㄱㅋㄲ"), consonant("ㄴㄹ"), consonant("ㄷㅌㄸ"),
                consonant("ㅂㅍㅃ"), consonant("ㅅㅎㅆ"), consonant("ㅈㅊㅉ"),
                arrow, consonant("ㅇㅁ"), punctuation,
            ]
        case .english:
            let letters = ["abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz"].map { group -> KeySpec in
                let g = shifted ? group.uppercased() : group
                return flickKey(g, g.map(String.init))
            }
            center = [flickKey("@#/&_", ["@", "#", "/", "&", "_"])] + letters + [
                arrow, punctuation,
                KeySpec(symbol: shifted ? "shift.fill" : "shift", kind: .shift),
            ]
        case .number:
            center = [
                digit("1", ["(", "-", ")"]), digit("2", ["₩", "$", "¥"]), digit("3", ["^", "%", "#"]),
                digit("4", ["{", "*", "}"]), digit("5", ["+", "×", "÷"]), digit("6", ["<", "=", ">"]),
                digit("7", ["[", ":", "]"]), digit("8", ["\"", "'", ";"]), digit("9", ["/", "\\", "|"]),
                arrow, digit("0", ["~", "…", "•"]), punctuation,
            ]
        }
        for i in center.indices { center[i].col = 1 + i % 3; center[i].row = i / 3 }
        return side + center
    }

    private static func jamo(_ tap: String, _ flicks: [Dir: String]) -> KeySpec {
        KeySpec(label: tap, kind: .text(taps: [tap], cycles: false), flicks: flicks)
    }

    /// Tap or west = first consonant, east = second, south = third (the tense one).
    private static func consonant(_ group: String) -> KeySpec {
        let g = group.map(String.init)
        var flicks: [Dir: String] = [.east: g[1], .west: g[0]]
        if g.count > 2 { flicks[.south] = g[2] }
        return KeySpec(label: "\(g[0]) \(g[1])", kind: .text(taps: [g[0]], cycles: false), flicks: flicks)
    }

    /// Tap = first character; flicks go west, north, east, south for the 2nd...5th (stock order).
    /// `cycles` is the stock multi-tap behaviour, off because this keyboard is flick-only.
    private static func flickKey(_ label: String, _ chars: [String]) -> KeySpec {
        KeySpec(label: label, kind: .text(taps: chars, cycles: false), flicks: flickMap(Array(chars.dropFirst())))
    }

    private static func digit(_ d: String, _ extras: [String]) -> KeySpec {
        KeySpec(label: d, sub: extras.joined(separator: " "), kind: .text(taps: [d], cycles: false), flicks: flickMap(extras))
    }

    private static func flickMap(_ chars: [String]) -> [Dir: String] {
        Dictionary(uniqueKeysWithValues: zip([Dir.west, .north, .east, .south], chars))
    }
}
