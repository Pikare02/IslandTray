import Foundation

enum Mode {
    case hangul, english, number
    /// 두벌식 and its two symbol pages, laid out in rows like the stock keyboard.
    case dubeol, dubeolNumber, dubeolSymbol

    var isTwoSet: Bool { self == .dubeol || self == .dubeolNumber || self == .dubeolSymbol }
}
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
    /// Row layouts (두벌식): left edge and width in tenths of the keyboard's width. `w == 0` means the 5-column grid.
    var x: CGFloat = 0, w: CGFloat = 0
}

enum Layout {
    /// What shift turns a 두벌식 key into.
    static let twoSetShift = ["ㅂ": "ㅃ", "ㅈ": "ㅉ", "ㄷ": "ㄸ", "ㄱ": "ㄲ", "ㅅ": "ㅆ", "ㅐ": "ㅒ", "ㅔ": "ㅖ"]

    /// The stock 두벌식 keyboard, with the clipboard and face-mark keys where its emoji key is.
    private static func rows(_ mode: Mode, _ settings: KeyboardClipboard.Settings) -> [KeySpec] {
        func letters(_ s: String, row: Int, x: CGFloat, w: CGFloat = 1) -> [KeySpec] {
            s.enumerated().map { i, c in
                KeySpec(label: String(c), kind: .text(taps: [String(c)], cycles: false), row: row, x: x + CGFloat(i) * w, w: w)
            }
        }
        func function(_ label: String = "", _ symbol: String? = nil, _ kind: KeyKind, row: Int, x: CGFloat, w: CGFloat) -> KeySpec {
            KeySpec(label: label, symbol: symbol, kind: kind, isFunction: true, row: row, x: x, w: w)
        }
        let punctuation = letters(".,?!'", row: 2, x: 1.5, w: 1.4)
        var keys: [KeySpec]
        switch mode {
        case .dubeolNumber:
            keys = letters("1234567890", row: 0, x: 0) + letters("-/:;()₩&@\"", row: 1, x: 0) + punctuation
                + [function("#+=", nil, .mode(.dubeolSymbol), row: 2, x: 0, w: 1.3)]
            // Flicked up, a key types the one in its place on the #+= page.
            for (i, symbol) in "[]{}#%^*+=_\\|~<>$£¥•".enumerated() where settings.shiftFlick { keys[i].flicks = [.north: String(symbol)] }
        case .dubeolSymbol:
            keys = letters("[]{}#%^*+=", row: 0, x: 0) + letters("_\\|~<>$£¥•", row: 1, x: 0) + punctuation
                + [function("123", nil, .mode(.dubeolNumber), row: 2, x: 0, w: 1.3)]
        default:
            keys = letters("ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", row: 0, x: 0) + letters("ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", row: 1, x: 0.5)
                + letters("ㅋㅌㅊㅍㅠㅜㅡ", row: 2, x: 1.5) + [function("", "shift", .shift, row: 2, x: 0, w: 1.3)]
            // Flicked up, a key types what shift would make of it.
            for i in keys.indices where settings.shiftFlick { if let tense = twoSetShift[keys[i].label] { keys[i].flicks = [.north: tense] } }
        }
        var clipboard = function("", "clipboard", .clipboard, row: 3, x: 1.25, w: 1.25)
        clipboard.flicks = [.north: "gearshape"]
        return keys + [
            function("", "delete.backward", .backspace, row: 2, x: 8.7, w: 1.3),
            mode == .dubeol ? function("123", nil, .mode(.dubeolNumber), row: 3, x: 0, w: 1.25)
                : function("한글", nil, .mode(.dubeol), row: 3, x: 0, w: 1.25),
            clipboard,
            function("스페이스", nil, .space, row: 3, x: 2.5, w: 5),
            // Beside a return key that gave up a key's width for it, so the space bar keeps stock's.
            KeySpec(label: "^_^", kind: .arrow, flicks: arrowFlicks, row: 3, x: 7.5, w: 1),
            function("", "return", .enter, row: 3, x: 8.5, w: 1.5),
        ]
    }

    static func keys(for mode: Mode, shifted: Bool = false, settings: KeyboardClipboard.Settings = .init()) -> [KeySpec] {
        if mode.isTwoSet { return rows(mode, settings) }
        let side: [KeySpec] = [
            KeySpec(label: "#123", kind: .mode(.number), isFunction: true, col: 0, row: 0),
            KeySpec(label: "ABC", kind: .mode(.english), isFunction: true, col: 0, row: 1),
            KeySpec(label: "한글", kind: .mode(.hangul), isFunction: true, col: 0, row: 2),
            KeySpec(label: "", symbol: "clipboard", kind: .clipboard, flicks: [.north: "gearshape"], isFunction: true, col: 0, row: 3),
            KeySpec(symbol: "delete.backward", kind: .backspace, isFunction: true, col: 4, row: 0),
            KeySpec(symbol: "return", kind: .enter, isFunction: true, col: 4, row: 2, rowSpan: 2),
            KeySpec(label: "띄어쓰기", kind: .space, isFunction: true, col: 4, row: 1),
        ]
        // Same key in every mode, labelled like the Japanese flick keyboard's face-mark key: cycles the last consonant,
        // else emoticons; flicks hanja and the one-handed sides.
        let arrow = KeySpec(label: "^_^", kind: .arrow,
                            flicks: arrowFlicks)
        let punctuation = flickKey(",.?!", [",", ".", "?", "!"])
        var center: [KeySpec]
        switch mode {
        case .hangul, .dubeol, .dubeolNumber, .dubeolSymbol:   // the row layouts returned above
            let consonant = { (group: String) in self.consonant(group, settings) }
            center = [
                jamo("ㅣ", settings.vowelFlick ? [.east: "ㅏ", .west: "ㅓ", .south: "ㅑ", .north: "ㅕ"] : [:]),
                jamo("ㆍ", [:]),
                jamo("ㅡ", settings.vowelFlick ? [.east: "ㅛ", .west: "ㅠ", .south: "ㅜ", .north: "ㅗ"] : [:]),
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

    /// The ^_^ key in every layout. Up: hanja. Sideways: one-handed, towards that side.
    private static let arrowFlicks: [Dir: String] = [.north: "漢字", .west: "keyboard.onehanded.left", .east: "keyboard.onehanded.right", .south: "LOG"]

    private static func jamo(_ tap: String, _ flicks: [Dir: String]) -> KeySpec {
        KeySpec(label: tap, kind: .text(taps: [tap], cycles: false), flicks: flicks)
    }

    /// Tap or west = first consonant, east = second, south = third (the tense one).
    /// No flicks at all with consonant flicks off; no south when the tense one is the bottom-left key's alone.
    private static func consonant(_ group: String, _ settings: KeyboardClipboard.Settings) -> KeySpec {
        let g = group.map(String.init)
        var flicks: [Dir: String] = settings.consonantFlick ? [.east: g[1], .west: g[0]] : [:]
        if g.count > 2, settings.consonantFlick, !settings.tenseButton { flicks[.south] = g[2] }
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
