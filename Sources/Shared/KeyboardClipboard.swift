import UIKit

/// The clipboard board as the flick keyboard sees it.
///
/// The app and its keyboard share no container on a free re-sign (see
/// `TraySettings`), so the board travels through a named pasteboard instead:
/// that needs only the same team. One pasteboard item per card, newest first.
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
    /// Small JPEG of an image card. The original sits beside it under `Meta.uti`.
    static let thumbType = "com.pikare.islandtray.keyboard.thumb"

    struct Meta: Codable {
        var name: String
        var uti: String
    }

    struct Card {
        /// Position in the pasteboard, for fetching the original later.
        var index: Int
        var name: String
        var uti: String
        var text: String?
        var thumbnail: UIImage?
    }

    /// nil when the app has not published anything (the Labs switch is off,
    /// or Full Access is). Originals are left unread: an extension has little
    /// memory and a board can hold several photos.
    static func cards() -> [Card]? {
        guard let board = UIPasteboard(name: pasteboardName, create: false) else { return nil }
        // Asked item by item: a whole-set query leaves out items lacking the type, which loses the alignment.
        func data(_ type: String, _ i: Int) -> Data? {
            board.data(forPasteboardType: type, inItemSet: IndexSet(integer: i))?.first as Any as? Data
        }
        return (0..<board.numberOfItems).compactMap { i in
            guard let meta = data(metaType, i).flatMap({ try? JSONDecoder().decode(Meta.self, from: $0) }) else { return nil }
            return Card(index: i, name: meta.name, uti: meta.uti,
                        text: data(textType, i).flatMap { String(data: $0, encoding: .utf8) },
                        thumbnail: data(thumbType, i).flatMap { UIImage(data: $0) })
        }
    }

    /// Puts a non-text card's original on the system clipboard, for the user to paste.
    static func copyToSystem(_ card: Card) -> Bool {
        guard let board = UIPasteboard(name: pasteboardName, create: false),
              let data = board.data(forPasteboardType: card.uti, inItemSet: IndexSet(integer: card.index))?.first as Any as? Data
        else { return false }
        UIPasteboard.general.setData(data, forPasteboardType: card.uti)
        return true
    }
}
