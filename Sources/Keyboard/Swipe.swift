import CoreGraphics
import Foundation

/// Slide typing for 두벌식: a finger path over the keys, matched against words by shape.
///
/// Each word is the line through the centres of its keys. The path and that line are both cut into
/// the same number of evenly spaced points, and the word whose points sit closest wins.
// ponytail: no frequency dictionary -- words are a short built-in list, what the user picked before,
// and the hanja dictionary's nouns, all ranked by shape alone. Ship a frequency list to rank properly.
enum Swipe {
    private static let initials = Array("ㄱㄱㄴㄷㄷㄹㅁㅂㅂㅅㅅㅇㅈㅈㅊㅋㅌㅍㅎ")
    private static let medials = ["ㅏ", "ㅐ", "ㅑ", "ㅐ", "ㅓ", "ㅔ", "ㅕ", "ㅔ", "ㅗ", "ㅗㅏ", "ㅗㅐ", "ㅗㅣ", "ㅛ", "ㅜ", "ㅜㅓ", "ㅜㅔ", "ㅜㅣ",
                                  "ㅠ", "ㅡ", "ㅡㅣ", "ㅣ"]
    private static let finals = ["", "ㄱ", "ㄱ", "ㄱㅅ", "ㄴ", "ㄴㅈ", "ㄴㅎ", "ㄷ", "ㄹ", "ㄹㄱ", "ㄹㅁ", "ㄹㅂ", "ㄹㅅ", "ㄹㅌ", "ㄹㅍ", "ㄹㅎ",
                                 "ㅁ", "ㅂ", "ㅂㅅ", "ㅅ", "ㅅ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]

    /// `text` as the keys that type it, in order: tense consonants as their plain key, compound
    /// vowels and final clusters as two. Jamo not yet in a syllable pass through. Nil for anything else.
    static func jamo(_ text: String) -> [Character]? {
        var out: [Character] = []
        for scalar in text.unicodeScalars {
            if (0x3131...0x3163).contains(scalar.value) { out.append(Character(scalar)); continue }
            guard (0xAC00...0xD7A3).contains(scalar.value) else { return nil }
            let s = Int(scalar.value - 0xAC00)
            out += [initials[s / 588]] + Array(medials[s % 588 / 28]) + Array(finals[s % 28])
        }
        return out
    }

    /// The keys a finger passes to write `word`, a key pressed twice in a row counted once.
    /// Nil when the word is not all Hangul.
    static func keys(_ word: String) -> [Character]? {
        jamo(word).map { all in all.reduce(into: []) { if $1 != $0.last { $0.append($1) } } }
    }

    /// The keys that could come next: of the words that start with what is typed so far, the key
    /// each one goes on with. Empty at the start of a word, where every key is as likely.
    // ponytail: every word weighs the same and the hanja dictionary is left out (too many words to
    // walk on every keystroke). A frequency list would make this a real prediction.
    static func nextKeys(after typed: String, in words: [[Character]]) -> Set<Character> {
        guard let head = jamo(typed), !head.isEmpty else { return [] }
        return Set(words.lazy.filter { $0.count > head.count && $0.starts(with: head) }.map { $0[head.count] })
    }

    static let commonJamo = common.compactMap(jamo)

    /// The syllable ranges ("가" ..< "나") of words that start on `key`, tense consonants included.
    static func ranges(startingOn key: Character) -> [(String, String)] {
        initials.indices.filter { initials[$0] == key }.map { i in
            let first = { (n: Int) in String(UnicodeScalar(UInt32(0xAC00 + n * 588))!) }
            return (first(i), i == 18 ? "\u{D7A4}" : first(i + 1))
        }
    }

    private static func resample(_ points: [CGPoint], _ n: Int = 32) -> [CGPoint] {
        guard points.count > 1 else { return Array(repeating: points.first ?? .zero, count: n) }
        var total: CGFloat = 0
        for i in 1..<points.count { total += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y) }
        guard total > 0 else { return Array(repeating: points[0], count: n) }
        var out = [points[0]], walked: CGFloat = 0, next = total / CGFloat(n - 1)
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i], d = hypot(b.x - a.x, b.y - a.y)
            while d > 0, walked + d >= next, out.count < n {
                let t = (next - walked) / d
                out.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                next += total / CGFloat(n - 1)
            }
            walked += d
        }
        while out.count < n { out.append(points[points.count - 1]) }
        return out
    }

    /// Mean distance between two lines of the same number of points, each point free to pair with
    /// one a little ahead or behind: a finger does not spend its time evenly along a word.
    private static func warped(_ a: [CGPoint], _ b: [CGPoint]) -> CGFloat {
        let n = a.count, band = 6
        var prev = [CGFloat](repeating: .infinity, count: n), row = prev
        for i in 0..<n {
            row = [CGFloat](repeating: .infinity, count: n)
            for j in max(0, i - band)...min(n - 1, i + band) {
                let d = hypot(a[i].x - b[j].x, a[i].y - b[j].y)
                let best = i == 0 && j == 0 ? 0 : min(prev[j], j > 0 ? min(row[j - 1], prev[j - 1]) : .infinity)
                row[j] = d + best
            }
            prev = row
        }
        return prev[n - 1] / CGFloat(n)
    }

    private static func length(_ p: [CGPoint]) -> CGFloat {
        zip(p, p.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// The consonant keys the path may have started on, nearest first.
    static func startKeys(_ start: CGPoint, centers: [Character: CGPoint], unit: CGFloat) -> [Character] {
        centers.filter { initials.contains($0.key) && hypot($0.value.x - start.x, $0.value.y - start.y) < unit * 1.1 }
            .sorted { hypot($0.value.x - start.x, $0.value.y - start.y) < hypot($1.value.x - start.x, $1.value.y - start.y) }
            .map(\.key)
    }

    /// The words the path most looks like, best first. `words` maps each word on offer to how much
    /// it is favoured (0 for none), in key widths of distance.
    static func decode(_ path: [CGPoint], centers: [Character: CGPoint], unit: CGFloat, words: [String: Double]) -> [String] {
        guard let start = path.first, let end = path.last, unit > 0 else { return [] }
        let drawn = resample(path), drawnLength = length(path)
        var scored: [(String, Double)] = []
        for (word, favour) in words {
            guard let keys = keys(word), keys.count > 1,
                  let first = centers[keys[0]], let last = centers[keys[keys.count - 1]],
                  hypot(first.x - start.x, first.y - start.y) < unit * 1.1,
                  hypot(last.x - end.x, last.y - end.y) < unit * 1.1 else { continue }
            let line = keys.compactMap { centers[$0] }
            let ratio = length(line) / max(drawnLength, 1)
            guard line.count == keys.count, ratio > 0.6, ratio < 1.6 else { continue }
            let cost = Double(warped(drawn, resample(line)) / unit) - favour
            if cost < 0.6 { scored.append((word, cost)) }
        }
        return scored.sorted { $0.1 < $1.1 }.prefix(8).map(\.0)
    }

    /// Everyday words and endings the hanja dictionary does not have, favoured over its nouns.
    static let common: [String] = """
    안녕 안녕하세요 안녕히 감사합니다 고맙습니다 고마워 고마워요 죄송합니다 미안 미안해 미안해요 괜찮아 괜찮아요 네 아니 아니요 아니야 응 그래 그래요
    그리고 그래서 그런데 그러나 하지만 그러면 그럼 그러니까 그냥 그렇게 이렇게 저렇게 어떻게 왜 뭐 뭐가 뭘 무엇 누구 누가 어디 어디서 언제 얼마 얼마나
    나 나는 내가 나도 나를 나한테 저 저는 제가 저도 저를 우리 우리는 우리가 너 너는 네가 너도 너를 당신 그 그는 그녀 이 이거 그거 저거 이것 그것 저것 여기 거기 저기
    오늘 내일 어제 지금 아까 나중에 이따가 요즘 항상 가끔 자주 벌써 아직 이미 곧 다시 또 먼저 같이 함께 혼자 모두 다 많이 조금 좀 더 덜 너무 정말 진짜 아주 매우 꽤 별로 전혀
    있어 있어요 있습니다 있는 있고 있어서 있으면 있었어 있었어요 없어 없어요 없습니다 없는 없고 없어서 없으면
    해 해요 합니다 하는 하고 해서 하면 했어 했어요 했습니다 할 할게 할게요 하자 하세요 해줘 해주세요 하지 하지만 하기 하는데 했는데
    가 가요 갑니다 가는 가고 가서 가면 갔어 갔어요 갈게 갈게요 가자 가세요 와 와요 옵니다 오는 오고 와서 오면 왔어 왔어요 올게 오세요
    봐 봐요 봅니다 보는 보고 봐서 보면 봤어 봤어요 볼게 보자 보세요 먹어 먹어요 먹는 먹고 먹어서 먹으면 먹었어 먹었어요 먹자 드세요
    알아 알아요 압니다 아는 알고 알겠어 알겠어요 알겠습니다 몰라 몰라요 모르겠어 모르겠어요 모릅니다
    좋아 좋아요 좋습니다 좋은 좋고 좋아서 좋았어 싫어 싫어요 싫은 같아 같아요 같은 같습니다 돼 돼요 됩니다 되는 되고 됐어 됐어요 안돼 안돼요
    줘 줘요 주세요 줄게 받아 받아요 받았어 말 말해 말해요 말했어 생각 생각해 생각해요 생각했어 사랑 사랑해 사랑해요 필요 필요해 필요해요
    사람 사람들 친구 가족 엄마 아빠 아버지 어머니 형 누나 오빠 언니 동생 아이 남자 여자 선생님 학생 회사 학교 집 방 문 길 차 밥 물 술 커피 돈 일 말 이름 얼굴 마음 몸 손 눈
    시간 날 날씨 아침 점심 저녁 밤 낮 주말 이번 다음 지난 처음 마지막 하나 둘 셋 번 개 명 분 시 년 월 일 때 것 거 수 중 안 밖 위 아래 앞 뒤 옆
    문제 이유 방법 결과 경우 부분 정도 이야기 얘기 질문 대답 연락 전화 문자 메시지 사진 영화 음악 노래 책 게임 여행 운동 공부 일본 한국 서울 영어 한국어 일본어
    큰 작은 많은 적은 새로운 다른 같은 어떤 모든 이런 그런 저런 예쁜 맛있는 재미있는 재미있어 맛있어 맛있어요 예뻐 예뻐요 힘들어 힘들어요 바빠 바빠요 피곤해 배고파 졸려
    확인 부탁 부탁드립니다 수고하셨습니다 수고하세요 축하합니다 축하해 잘 잘자 잘가 잘했어 화이팅 대박 헐 ㅋㅋ
    딱 꼭 꽉 꾹 쭉 쏙 싹 뚝 똑 빨리 빨리빨리 깜짝 깜빡 깨끗 깨끗이 깨끗해 깨끗한 따로 따라 따라서 따뜻해 따뜻한 떡 떡볶이 땅 땀 딸 뼈 뿌리 빵 뿐 꿈 꽃 끝 끈 꼬리 껌
    싸 싸다 싸요 싼 비싸 비싸다 비싸요 비싼 써 써요 쓰다 쓰는 썼어 쓸게 쓰레기 씨 씩 쌀 쌍 쏘다 쏴 짜 짜다 짜요 짠 짧은 짧아 짝 짜증 짜증나 쪽 이쪽 그쪽 저쪽 오른쪽 왼쪽 찌개 김치찌개 된장찌개
    까지 까요 깎아 깨 깼어 꺼 꺼내 껴 꼴 꼼꼼 꽤나 꾸준히 꿀 끄다 꺼요 끊어 끓여 끼리 낄 뜨거워 뜨거운 뜻 떠나 떨어져 떠들어 똑같아 똑같은 똑똑해 뛰어 뛰다 뜬 띠 때문 때문에 때마다 그때 이때
    바쁘다 바쁜 기뻐 기뻐요 기쁜 슬퍼 아파 아파요 아픈 예쁘다 나빠 나빠요 나쁜 배고파 고파 뽑아 뽀뽀 뻔 빼고 빼 뺐어 빠져 빠른 빠르게 오빠가 아빠가 아저씨 아가씨 글쎄 글쎄요 솜씨 날씨가 말씀 말씀드리 씻어 씻고
    어쩌면 어쩔 어쩌다 어째서 어쨌든 진짜로 가짜 공짜 첫째 둘째 셋째 일찍 살짝 잠깐 잠깐만 깜짝이야 얼른 이따 있다 있다가 없다 없어 없어요 없는 없으면 없었어 했다 했지 했고 했으니까 갔다 왔다 봤다 됐다 였어 였다 이었어
    """.split(whereSeparator: \.isWhitespace).map(String.init)
}
