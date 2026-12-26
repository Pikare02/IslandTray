import Foundation

/// Hangul word -> hanja candidates, from hanja.tsv ("word\thanja1,hanja2\n", sorted by UTF-8 bytes).
/// The file is memory-mapped and binary-searched so the extension never loads it whole.
enum Hanja {
    private static let data: Data? = Bundle(for: KeyboardViewController.self)
        .url(forResource: "hanja", withExtension: "tsv")
        .flatMap { try? Data(contentsOf: $0, options: .alwaysMapped) }

    static func lookup(_ word: String) -> [String] {
        guard let data, !word.isEmpty else { return [] }
        let key = Array(word.utf8) + [9] // word followed by the tab separator
        return data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) -> [String] in
            var lo = 0, hi = buf.count // both always sit on a line start
            while lo < hi {
                var start = (lo + hi) / 2
                while start > lo, buf[start - 1] != 10 { start -= 1 }
                var end = start
                while end < hi, buf[end] != 10 { end += 1 }

                var order = 0
                for (i, k) in key.enumerated() {
                    let b = start + i < end ? buf[start + i] : 0
                    if b != k { order = b < k ? -1 : 1; break }
                }
                if order == 0 {
                    let values = UnsafeRawBufferPointer(rebasing: buf[(start + key.count)..<end])
                    return String(decoding: values, as: UTF8.self).split(separator: ",").map(String.init)
                }
                if order < 0 { lo = min(end + 1, hi) } else { hi = start }
            }
            return []
        }
    }

    /// Every word from `lower` up to (not including) `upper`, in file order. For slide typing, which
    /// wants the words that start with one consonant: the file is sorted, so they sit together.
    static func words(from lower: String, upTo upper: String) -> [String] {
        guard let data else { return [] }
        return data.withUnsafeBytes { (buf: UnsafeRawBufferPointer) -> [String] in
            func bound(_ key: [UInt8]) -> Int {
                var lo = 0, hi = buf.count
                while lo < hi {
                    var start = (lo + hi) / 2
                    while start > lo, buf[start - 1] != 10 { start -= 1 }
                    var end = start
                    while end < hi, buf[end] != 10 { end += 1 }
                    var less = false
                    for (i, k) in key.enumerated() {
                        let b = start + i < end ? buf[start + i] : 0
                        if b != k { less = b < k; break }
                    }
                    if less { lo = min(end + 1, hi) } else { hi = start }
                }
                return lo
            }
            var out: [String] = [], i = bound(Array(lower.utf8))
            let stop = bound(Array(upper.utf8))
            while i < stop {
                var tab = i
                while tab < stop, buf[tab] != 9, buf[tab] != 10 { tab += 1 }
                out.append(String(decoding: UnsafeRawBufferPointer(rebasing: buf[i..<tab]), as: UTF8.self))
                while i < stop, buf[i] != 10 { i += 1 }
                i += 1
            }
            return out
        }
    }

    // MARK: Whole-block candidates

    struct Candidate {
        let text: String
        /// (hangul, chosen conversion) pairs to remember when this candidate is picked.
        let learn: [[String]]
    }

    private static let picksFile: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("hanja-picks.json")
    }()

    /// How often the user picked each conversion: hangul -> conversion -> count.
    private static var picks = savedPicks()

    private static func savedPicks() -> [String: [String: Int]] {
        (try? Data(contentsOf: picksFile)).flatMap { try? JSONDecoder().decode([String: [String: Int]].self, from: $0) } ?? [:]
    }

    /// Drops this process's copy for what is on disk now.
    static func reload() { picks = savedPicks() }

    static func forget() {
        picks = [:]
        try? FileManager.default.removeItem(at: picksFile)
    }

    static func learn(_ pairs: [[String]]) {
        for p in pairs where p.count == 2 { picks[p[0], default: [:]][p[1], default: 0] += 1 }
        if let data = try? JSONEncoder().encode(picks) { try? data.write(to: picksFile, options: .atomic) }
    }

    /// Dictionary entries for `word`, the user's own picks first, then dictionary order.
    // ponytail: the dictionary carries no word-frequency data, so the base order is libhangul's; add a frequency table if that ranks badly.
    static func ranked(_ word: String) -> [String] {
        let count = picks[word] ?? [:]
        let first = preferred[word] ?? []
        return (first + lookup(word).filter { !first.contains($0) }).enumerated()
            .sorted { (count[$0.element] ?? 0, -$0.offset) > (count[$1.element] ?? 0, -$1.offset) }
            .map(\.element)
    }

    /// Every way to convert a space-delimited block: the whole block, a leading word with the rest
    /// kept as typed ("朝鮮의"), a leading word with the rest converted too ("朝鮮衣"), and words inside it.
    static func candidates(for block: String) -> [Candidate] {
        let chars = Array(block)
        let n = chars.count
        guard n > 0 else { return [] }
        var out: [Candidate] = [], seen = Set<String>()
        func add(_ text: String, _ learn: [[String]]) {
            guard text != block, seen.insert(text).inserted else { return }
            out.append(Candidate(text: text, learn: [[block, text]] + learn))
        }
        // What the user picked for exactly this block before.
        for (text, _) in (picks[block] ?? [:]).sorted(by: { $0.value > $1.value }) { add(text, []) }
        for h in ranked(block) { add(h, []) }
        // A name: surname hanja, then the given name as a word ("朴俊英") or left for one-by-one picking ("朴준영").
        if (2...4).contains(n), let family = surnames[chars[0]] {
            let given = String(chars[1...])
            for s in family {
                for g in ranked(given).prefix(6) { add(s + g, [[String(chars[0]), s], [given, g]]) }
            }
            for s in family { add(s + given, [[String(chars[0]), s]]) }
        }
        // A compound the dictionary only knows in parts ("三星電子", "現代自動車의").
        let parts = segments(chars)
        if parts.count > 1 {
            let options = parts.map { $0.count > 1 ? ranked($0) : [] }
            func join(_ swap: Int?, _ k: Int) -> (String, [[String]]) {
                var text = "", learn: [[String]] = []
                for (i, part) in parts.enumerated() {
                    guard let h = options[i].dropFirst(i == swap ? k : 0).first else { text += part; continue }
                    text += h
                    learn.append([part, h])
                }
                return (text, learn)
            }
            let best = join(nil, 0)
            add(best.0, best.1)
            for i in parts.indices { for k in 1..<max(min(options[i].count, 4), 1) { let v = join(i, k); add(v.0, v.1) } }
        }
        // Leading word, longest first; single syllables wait until the end.
        for len in stride(from: n - 1, through: 2, by: -1) {
            let head = String(chars[..<len]), tail = String(chars[len...])
            let heads = ranked(head)
            for h in heads.prefix(8) { add(h + tail, [[head, h]]) }
            let tails = ranked(tail)
            for h in heads.prefix(3) { for t in tails.prefix(5) { add(h + t, [[head, h], [tail, t]]) } }
        }
        // Words that start later in the block.
        for start in 1..<max(n - 1, 1) {
            for end in stride(from: n, through: start + 2, by: -1) {
                let word = String(chars[start..<end])
                let hs = ranked(word)
                guard !hs.isEmpty else { continue }
                for h in hs.prefix(4) { add(String(chars[..<start]) + h + String(chars[end...]), [[word, h]]) }
                break
            }
        }
        if n > 1 {
            let head = String(chars[0]), tail = String(chars[1...])
            for h in ranked(head).prefix(5) { add(h + tail, [[head, h]]) }
        }
        return Array(out.prefix(60))
    }

    static func isHangul(_ c: Character) -> Bool { ("\u{AC00}"..."\u{D7A3}").contains(c) }

    /// Fewest pieces covering `chars`, each a dictionary word of two or more syllables or a single syllable left as typed.
    private static func segments(_ chars: [Character]) -> [String] {
        let n = chars.count
        var cost = [0] + Array(repeating: Int.max, count: n), from = Array(repeating: 0, count: n + 1)
        for end in 1...n {
            for start in max(0, end - 8)..<end where cost[start] != Int.max {
                let single = end - start == 1
                guard single || !ranked(String(chars[start..<end])).isEmpty else { continue }
                let c = cost[start] + (single ? 3 : 1)
                if c < cost[end] { cost[end] = c; from[end] = start }
            }
        }
        var out: [String] = [], end = n
        while end > 0 { out.insert(String(chars[from[end]..<end]), at: 0); end = from[end] }
        return out
    }

    // ponytail: hand-kept lists, not a names dictionary; grow them or bundle a proper-noun table if they fall short.
    /// Hanja of common Korean surnames, most common reading first.
    private static let surnames: [Character: [String]] = [
        "김": ["金"], "이": ["李"], "박": ["朴"], "최": ["崔"], "정": ["鄭", "丁", "程"], "강": ["姜", "康"], "조": ["趙", "曺"],
        "윤": ["尹"], "장": ["張", "蔣", "章"], "임": ["林", "任"], "한": ["韓"], "오": ["吳"], "서": ["徐"], "신": ["申", "辛", "愼"],
        "권": ["權"], "황": ["黃"], "안": ["安"], "송": ["宋"], "류": ["柳"], "유": ["柳", "劉", "兪", "庾"], "전": ["全", "田", "錢"],
        "홍": ["洪"], "고": ["高"], "문": ["文"], "양": ["梁", "楊"], "손": ["孫"], "배": ["裵"], "백": ["白"], "허": ["許"], "남": ["南"],
        "심": ["沈"], "노": ["盧", "魯"], "하": ["河", "夏"], "곽": ["郭"], "성": ["成"], "차": ["車"], "주": ["朱", "周"], "우": ["禹"],
        "구": ["具"], "민": ["閔"], "나": ["羅"], "라": ["羅"], "진": ["陳", "秦", "晉"], "지": ["池"], "엄": ["嚴"], "채": ["蔡"],
        "원": ["元"], "천": ["千"], "방": ["方", "房"], "공": ["孔"], "현": ["玄"], "함": ["咸"], "변": ["卞", "邊"], "염": ["廉"],
        "여": ["呂"], "추": ["秋"], "도": ["都"], "소": ["蘇"], "석": ["石"], "선": ["宣"], "설": ["薛"], "마": ["馬"], "길": ["吉"],
        "연": ["延"], "위": ["魏"], "표": ["表"], "명": ["明"], "기": ["奇"], "반": ["潘"], "왕": ["王"], "금": ["琴"], "옥": ["玉"],
        "육": ["陸"], "인": ["印"], "맹": ["孟"], "제": ["諸"], "모": ["牟"], "탁": ["卓"], "국": ["鞠"], "어": ["魚"], "은": ["殷"],
        "편": ["片"], "용": ["龍"],
    ]

    /// Readings whose proper-noun hanja the dictionary lacks or ranks low; these go first.
    private static let preferred: [String: [String]] = [
        "삼성": ["三星"], "현대": ["現代"], "대한": ["大韓"], "한국": ["韓國"], "조선": ["朝鮮"], "고려": ["高麗"], "신라": ["新羅"],
        "백제": ["百濟"], "고구려": ["高句麗"], "대우": ["大宇"], "금성": ["金星"], "한화": ["韓華"], "두산": ["斗山"], "효성": ["曉星"],
        "한진": ["韓進"], "금호": ["錦湖"], "쌍용": ["雙龍"], "기아": ["起亞"], "포항": ["浦項"], "농협": ["農協"], "신한": ["新韓"],
        "국민": ["國民"], "기업": ["企業"], "은행": ["銀行"], "전자": ["電子"], "중공업": ["重工業"], "건설": ["建設"], "화학": ["化學"],
        "생명": ["生命"], "증권": ["證券"], "물산": ["物産"], "항공": ["航空"], "자동차": ["自動車"], "제철": ["製鐵"], "제약": ["製藥"],
        "주식회사": ["株式會社"], "유한회사": ["有限會社"], "대학교": ["大學校"], "일본": ["日本"], "중국": ["中國"], "미국": ["美國"],
        "영국": ["英國"], "독일": ["獨逸"], "동경": ["東京"], "북경": ["北京"], "대만": ["臺灣"], "부산": ["釜山"], "대구": ["大邱"],
        "인천": ["仁川"], "광주": ["光州"], "대전": ["大田"], "울산": ["蔚山"], "경기": ["京畿"], "강원": ["江原"], "충청": ["忠淸"],
        "전라": ["全羅"], "경상": ["慶尙"], "제주": ["濟州"], "평양": ["平壤"],
    ]
}
