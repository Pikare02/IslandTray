import UIKit

/// The clipboard board as the flick keyboard sees it.
///
/// The app and its keyboard share no container on a free re-sign (see
/// `TraySettings`), so the board travels through a named pasteboard instead:
/// that needs only the same team. One pasteboard item per card, newest first:
/// its text or a small picture. An image's original waits in a pasteboard of
/// its own (`originalName`), so the list stays a few hundred KB however large
/// the photos are -- one 40 MB write of everything did not survive a real device.
/// The keyboard must have Full Access to read it at all.
///
/// This file is everything the keyboard compiles; the writing side lives in
/// `KeyboardClipboardPublisher.swift` and stays out of the extension.
enum KeyboardClipboard {
    static let pasteboardName = UIPasteboard.Name("com.pikare.islandtray.keyboard-clipboard")
    /// JSON `Meta`.
    static let metaType = "com.pikare.islandtray.keyboard.meta"
    /// UTF-8 text of a text card.
    static let textType = "com.pikare.islandtray.keyboard.text"
    /// Small JPEG of an image card.
    static let thumbType = "com.pikare.islandtray.keyboard.thumb"

    /// The app's keyboard settings, which the keyboard cannot read from the
    /// app's own defaults either: one byte each, in an item of their own at
    /// the end of the card list. A pasteboard of their own did not reach the
    /// keyboard on a real device, and this list is the one that does.
    static let settingsType = "com.pikare.islandtray.keyboard.settings"

    struct Settings {
        /// Whether picking a completion adds a space.
        var spacesAfterPick = true
        /// 0 (off) to 4; 3 is the keyboard as it was before there was a setting, 4 is beyond it.
        var haptic = 3, sound = 3
        /// Each goes up when the user asks the keyboard to forget that kind of thing it learned.
        var forgetWords = 0, forgetHanja = 0
        /// Cheonjiin: whether ㅣ ㅡ flick out the finished vowels, and whether consonant keys flick at all.
        var vowelFlick = true, consonantFlick = true
        /// With consonant flicks on: no downward flick, and the bottom-left key only makes the tense consonant.
        var tenseButton = false
        /// 두벌식: whether a key flicked up types what shift would make of it.
        var shiftFlick = true
        /// Whether shift tapped twice locks (두벌식 and the English layout).
        var capsLock = true
        /// Whether holding shift locks it.
        var capsLockHold = true
        /// 두벌식: whether sliding across the keys writes a word. Off unless asked for.
        var swipe = false
        /// Keys the word being typed could continue with take a little of their neighbours' room.
        var adaptive = false

        init(_ bytes: Data? = nil) {
            guard let bytes = bytes.map(Array.init), bytes.count >= 3 else { return }
            spacesAfterPick = bytes[0] != 0
            haptic = min(Int(bytes[1]), 4)
            sound = min(Int(bytes[2]), 4)
            if bytes.count > 4 { forgetWords = Int(bytes[3]); forgetHanja = Int(bytes[4]) }
            // Bits set mean "changed from the default", so a list written before these existed reads the same.
            if bytes.count > 5 { vowelFlick = bytes[5] & 1 == 0; consonantFlick = bytes[5] & 2 == 0; tenseButton = bytes[5] & 4 != 0; shiftFlick = bytes[5] & 8 == 0; capsLock = bytes[5] & 16 == 0; capsLockHold = bytes[5] & 32 == 0; swipe = bytes[5] & 64 != 0; adaptive = bytes[5] & 128 != 0 }
        }

        var bytes: Data {
            Data([spacesAfterPick ? 1 : 0, UInt8(haptic), UInt8(sound), UInt8(forgetWords % 256), UInt8(forgetHanja % 256),
                  (vowelFlick ? 0 : 1) | (consonantFlick ? 0 : 2) | (tenseButton ? 4 : 0) | (shiftFlick ? 0 : 8) | (capsLock ? 0 : 16) | (capsLockHold ? 0 : 32) | (swipe ? 64 : 0) | (adaptive ? 128 : 0)])
        }
    }

    /// What the app last said, as the keyboard reads it. Kept in the
    /// keyboard's own defaults too, for when the list is not there to ask.
    static var settings: Settings {
        let found = UIPasteboard(name: pasteboardName, create: false)?
            .data(forPasteboardType: settingsType, inItemSet: nil)?.first as? Data
        if let found { UserDefaults.standard.set(found, forKey: settingsType) }
        return Settings(found ?? UserDefaults.standard.data(forKey: settingsType))
    }

    struct Meta: Codable {
        var id: String
        var name: String
        var uti: String
    }

    /// Where the original of the image card `id` is kept.
    static func originalName(_ id: String) -> UIPasteboard.Name {
        UIPasteboard.Name("\(pasteboardName.rawValue).\(id)")
    }

    struct Card {
        var id: String
        var name: String
        var uti: String
        var text: String?
        var thumbnail: UIImage?
    }

    /// nil when the app has not published anything (the Labs switch is off,
    /// or Full Access is). Originals are left unread: an extension has little
    /// memory and a board can hold several photos.
    /// Goes up with every write to the card list, from either side.
    static var changeCount: Int { UIPasteboard(name: pasteboardName, create: false)?.changeCount ?? -1 }

    static func cards() -> [Card]? {
        guard let board = UIPasteboard(name: pasteboardName, create: false) else { return nil }
        // Asked item by item: a whole-set query leaves out items lacking the type, which loses the alignment.
        func data(_ type: String, _ i: Int) -> Data? {
            board.data(forPasteboardType: type, inItemSet: IndexSet(integer: i))?.first as Any as? Data
        }
        return (0..<board.numberOfItems).compactMap { i in
            guard let meta = data(metaType, i).flatMap({ try? JSONDecoder().decode(Meta.self, from: $0) }) else { return nil }
            return Card(id: meta.id, name: meta.name, uti: meta.uti,
                        text: data(textType, i).flatMap { String(data: $0, encoding: .utf8) },
                        thumbnail: data(thumbType, i).flatMap { UIImage(data: $0) })
        }
    }

    /// Ids of the cards the keyboard removed, one per line, in an item of their own in the card list.
    /// The keyboard cannot reach the app's board, and a pasteboard the keyboard made itself did not
    /// reach the app: the list is the one thing both read. The app leaves these cards out of what it
    /// hands over, and removes them from its board when it is next in front.
    static let deletedType = "com.pikare.islandtray.keyboard.deleted"

    static var deleted: [String] {
        let found = UIPasteboard(name: pasteboardName, create: false)?
            .data(forPasteboardType: deletedType, inItemSet: nil)?.first as? Data
        return found.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: "\n").map(String.init) ?? []
    }

    /// The card list with `ids` noted as removed: none of their cards, and one item naming them.
    static func noting(deleted ids: [String], in items: [[String: Any]]) -> [[String: Any]] {
        let kept = items.filter { item in
            guard item[deletedType] == nil else { return false }
            let id = (item[metaType] as? Data).flatMap { try? JSONDecoder().decode(Meta.self, from: $0) }?.id
            return id.map { !ids.contains($0) } ?? true
        }
        return ids.isEmpty ? kept : kept + [[deletedType: Data(ids.joined(separator: "\n").utf8)]]
    }

    /// The keyboard's side of removing a card: gone from its list now, from the app's board later.
    static func delete(_ card: Card) {
        guard let board = UIPasteboard(name: pasteboardName, create: false) else { return }
        board.items = noting(deleted: deleted + [card.id], in: board.items)
        UIPasteboard.remove(withName: originalName(card.id))
    }

    /// Puts a non-text card's original on the system clipboard, for the user to paste.
    static func copyToSystem(_ card: Card) -> Bool {
        // Whatever type the app stored it under: an oversized photo arrives as a JPEG, not as `card.uti`.
        guard let board = UIPasteboard(name: originalName(card.id), create: false),
              let type = board.types.first, let data = board.data(forPasteboardType: type)
        else { return false }
        UIPasteboard.general.setData(data, forPasteboardType: type)
        return true
    }
}
