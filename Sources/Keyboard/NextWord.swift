import Foundation

/// Next-word prediction learned from what the user types: counts of "previous word -> next word".
/// Stored only in the keyboard's own container; nothing leaves the device.
// ponytail: starts empty and grows without a cap; seed with a corpus or prune rare pairs if it gets big.
struct NextWord {
    private var pairs: [String: [String: Int]] = [:]
    private var dirty = false

    private static let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("nextword.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.file),
           let saved = try? JSONDecoder().decode([String: [String: Int]].self, from: data) {
            pairs = saved
        }
    }

    private static func words(_ context: String) -> [Substring] {
        context.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation })
    }

    /// Call when a word has just been finished; `context` is the text before the cursor.
    mutating func learn(from context: String) {
        let w = Self.words(context).suffix(2)
        guard let next = w.last, next.count < 20 else { return }
        pairs["", default: [:]][String(next), default: 0] += 1   // "" holds plain word counts
        dirty = true
        guard w.count == 2, let prev = w.first, prev.count < 20 else { return }
        pairs[String(prev), default: [:]][String(next), default: 0] += 1
    }

    /// Most frequent followers of the last word in `context`.
    func predict(after context: String) -> [String] {
        guard let prev = Self.words(context).last, let next = pairs[String(prev)] else { return [] }
        return next.sorted { $0.value > $1.value }.prefix(8).map(\.key)
    }

    /// Every word typed before.
    var known: [String] { Array((pairs[""] ?? [:]).keys) }

    /// Previously typed words that start with `prefix`, most used first.
    func complete(_ prefix: String) -> [String] {
        (pairs[""] ?? [:]).filter { $0.key.hasPrefix(prefix) && $0.key != prefix }
            .sorted { $0.value > $1.value }.prefix(5).map(\.key)
    }

    mutating func forget() {
        pairs = [:]
        dirty = false
        try? FileManager.default.removeItem(at: Self.file)
    }

    mutating func save() {
        guard dirty, let data = try? JSONEncoder().encode(pairs) else { return }
        try? data.write(to: Self.file, options: .atomic)
        dirty = false
    }
}
