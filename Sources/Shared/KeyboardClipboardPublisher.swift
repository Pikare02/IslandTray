import ImageIO
import UIKit
import UniformTypeIdentifiers

extension KeyboardClipboard {
    /// How much of the board the keyboard is handed.
    // ponytail: text and images only, newest 20, large images scaled down;
    // other files are skipped. Lift the caps if the keyboard gets an App Group.
    static let maxCards = 20
    static let maxTextBytes = 100_000
    /// An image over this is handed over scaled down rather than left out.
    /// The keyboard reads an original only when its card is tapped, one at a
    /// time, so this is about what one copy costs an extension, not the board.
    static let maxImageBytes = 8_000_000
    static let scaledImagePixels = 2048
    /// All originals together. Each is written once, in a pasteboard of its own.
    static let maxTotalBytes = 48_000_000

    /// Rewrites the keyboard's copy of the clipboard board from `items` while
    /// the Labs switch is on. Called after every store mutation; the file
    /// reads happen off the caller's thread.
    ///
    /// Off, it does nothing rather than erase: an extension without the App
    /// Group reads the switch as off whatever the app set, and must not wipe
    /// what the app published. Erasing is `unpublish()`, the switch's own job.
    /// Publishing and erasing take turns here, so an older snapshot cannot
    /// land after a newer one, nor a publish after the switch's erase.
    private static let queue = DispatchQueue(label: "com.pikare.islandtray.keyboard-clipboard", qos: .userInitiated)

    static func publish(_ items: [TrayItem]) {
        guard TraySettings().flickKeyboardEnabled else { return }
        let board = items.filter { $0.boardOrTray == .clipboard }.sorted { $0.addedAt > $1.addedAt }
        queue.async {
            // What the keyboard removed stays out, even before the app has removed it from the board.
            // ponytail: a card removed on the keyboard during this write is lost from the note; it comes back once.
            let gone = deleted
            let newest = board.filter { !gone.contains($0.id.uuidString) }
            let before = publishedIDs()
            // A card's picture is made once: decoding every photo again on each change is what made this slow.
            var thumbs: [String: Data] = [:], texts: [String: Data] = [:]
            for old in UIPasteboard(name: pasteboardName, create: false)?.items ?? [] {
                guard let meta = (old[metaType] as? Data).flatMap({ try? JSONDecoder().decode(Meta.self, from: $0) }) else { continue }
                thumbs[meta.id] = old[thumbType] as? Data
                texts[meta.id] = old[textType] as? Data
            }
            // What each original out there weighs, by card: a PNG is not the size of its file.
            var sizes = TraySettings.store.dictionary(forKey: recordKey) as? [String: Int] ?? [:]
            var entries: [[String: Any]] = [], kept = Set<String>(), budget = maxTotalBytes
            for item in newest where entries.count < maxCards {
                let id = item.id.uuidString
                guard let entry = entry(for: item, thumb: thumbs[id], text: texts[id]) else { continue }
                if entry[thumbType] != nil {
                    // An original is written once and left alone after that:
                    // only the small list is rewritten on each board change.
                    var cost = sizes[id] ?? min(item.size, maxImageBytes)
                    // No weight on record means an earlier version wrote it, in whatever format it had.
                    if sizes[id] == nil || UIPasteboard(name: originalName(id), create: false) == nil {
                        guard TraySettings().flickKeyboardEnabled, let (type, data) = original(of: item),
                              data.count <= budget else { continue }
                        cost = data.count
                        // Noted before it is written, so an original whose list never lands can still be erased.
                        sizes[id] = cost
                        TraySettings.store.set(sizes, forKey: recordKey)
                        UIPasteboard(name: originalName(id), create: true)?.setData(data, forPasteboardType: type)
                    } else if cost > budget {
                        continue
                    }
                    budget -= cost
                }
                entries.append(entry)
                kept.insert(id)
            }
            for id in before.subtracting(kept) { UIPasteboard.remove(withName: originalName(id)) }
            // The switch may have gone off while the files were being read.
            guard TraySettings().flickKeyboardEnabled else { return }
            var settings = Settings()
            settings.spacesAfterPick = TraySettings().keyboardSpacesAfterPick
            settings.haptic = TraySettings().keyboardHapticLevel
            settings.sound = TraySettings().keyboardSoundLevel
            settings.vowelFlick = TraySettings.store.object(forKey: "keyboardVowelFlick") as? Bool ?? true
            settings.consonantFlick = TraySettings.store.object(forKey: "keyboardConsonantFlick") as? Bool ?? true
            settings.tenseButton = TraySettings.store.bool(forKey: "keyboardTenseButton")
            settings.shiftFlick = TraySettings.store.object(forKey: "keyboardShiftFlick") as? Bool ?? true
            settings.capsLock = TraySettings.store.object(forKey: "keyboardCapsLock") as? Bool ?? true
            settings.capsLockHold = TraySettings.store.object(forKey: "keyboardCapsLockHold") as? Bool ?? true
            settings.swipe = TraySettings.store.bool(forKey: "keyboardSwipe")
            settings.adaptive = TraySettings.store.bool(forKey: "keyboardAdaptive")
            settings.forgetWords = TraySettings.store.integer(forKey: "keyboardForgetWords")
            settings.forgetHanja = TraySettings.store.integer(forKey: "keyboardForgetHanja")
            entries.append([settingsType: settings.bytes])
            // Thrown away and made anew, never written over: on a device a list written over an
            // existing one reads back here as written, yet the keyboard goes on seeing the old one.
            UIPasteboard.remove(withName: pasteboardName)
            UIPasteboard(name: pasteboardName, create: true)?.items = noting(deleted: gone, in: entries)
            // What was handed over last and what reads back, for the settings screen: the keyboard
            // cannot say why a card is missing, and a write refused in the background fails silently.
            let back = UIPasteboard(name: pasteboardName, create: false)?.numberOfItems ?? -1
            TraySettings.store.set("\(Date().formatted(date: .omitted, time: .standard)) · \(entries.count - 1)/\(board.count) · \(back)",
                                   forKey: "keyboardClipboardLastWrite")
            TraySettings.store.set(sizes.filter { kept.contains($0.key) }, forKey: recordKey)
        }
        // Leaving the app right after a change must not freeze the write half done until the app is
        // next opened: hold the process awake until the queue has caught up.
        ProcessInfo.processInfo.performExpiringActivity(withReason: "keyboard clipboard") { expired in
            if !expired { queue.sync {} }
        }
    }

    /// Hands the keyboard its settings: they travel with the card list, so the list is written again.
    static func publishSettings() {
        // Where 1.13.4 to 1.13.7 kept them.
        UIPasteboard.remove(withName: UIPasteboard.Name("com.pikare.islandtray.keyboard-settings"))
        publish((try? TrayStore.shared.load()) ?? [])
    }

    /// Returns once everything asked for so far is with the keyboard. A
    /// shortcut waits on this: its process is suspended the moment it ends.
    static func flush() async {
        await withCheckedContinuation { done in queue.async { done.resume() } }
    }

    /// The app has removed `ids` from its board: they need no note any more.
    static func forgetDeleted(_ ids: [String]) {
        queue.async {
            guard let board = UIPasteboard(name: pasteboardName, create: false) else { return }
            board.items = noting(deleted: deleted.filter { !ids.contains($0) }, in: board.items)
        }
    }

    /// The switch off and on again, in one go: every pasteboard thrown away and written anew. What
    /// the keyboard's sync button asks for -- a list that will not update has come back this way.
    static func republish(_ items: [TrayItem]) {
        queue.async {
            let gone = deleted
            for id in publishedIDs() { UIPasteboard.remove(withName: originalName(id)) }
            UIPasteboard.remove(withName: pasteboardName)
            TraySettings.store.removeObject(forKey: recordKey)
            // The cards removed on the keyboard must outlive the list that named them.
            if !gone.isEmpty { UIPasteboard(name: pasteboardName, create: true)?.items = noting(deleted: gone, in: []) }
        }
        publish(items)
    }

    static func unpublish() {
        queue.async {
            for id in publishedIDs() { UIPasteboard.remove(withName: originalName(id)) }
            UIPasteboard.remove(withName: pasteboardName)
            TraySettings.store.removeObject(forKey: recordKey)
        }
    }

    private static let recordKey = "keyboardClipboardOriginals"

    /// Every card that may have an original out there: the ones the keyboard's
    /// list names, and the ones noted here in case that list was never written.
    private static func publishedIDs() -> Set<String> {
        var ids = Set((TraySettings.store.dictionary(forKey: recordKey) ?? [:]).keys)
        guard let board = UIPasteboard(name: pasteboardName, create: false) else { return ids }
        let metas = board.data(forPasteboardType: metaType, inItemSet: nil) ?? []
        ids.formUnion(metas.compactMap { ($0 as? Data).flatMap { try? JSONDecoder().decode(Meta.self, from: $0) }?.id })
        return ids
    }

    /// A photo goes over as the file it is; one too large goes over smaller, as a PNG if it is one.
    private static func original(of item: TrayItem) -> (String, Data)? {
        if item.size <= maxImageBytes, let data = try? Data(contentsOf: item.fileURL) { return (item.uti, data) }
        let source = CGImageSourceCreateWithURL(item.fileURL as CFURL, nil)
        // 4096 px is how it was stored, and that is what did not fit.
        if item.uti == UTType.png.identifier,
           let data = png(of: source, atMost: maxImageBytes, sizes: [scaledImagePixels, 1280]) {
            return (item.uti, data)
        }
        return scaled(source, pixels: scaledImagePixels)?.jpegData(compressionQuality: 0.85).map { (UTType.jpeg.identifier, $0) }
    }

    /// A photo on its way onto the clipboard board, as a PNG, while the
    /// setting asks for one; nil leaves it as it came.
    // ponytail: long side capped at 4096 px, and an animated WebP stops moving
    // as a GIF would; keep the frames if anyone copies those.
    static func pngForBoard(_ source: CGImageSource?) -> Data? {
        guard TraySettings().clipboardSavesPNG, let source, let type = CGImageSourceGetType(source) as String?,
              let uti = UTType(type), uti.conforms(to: .image), uti != .png, uti != .gif else { return nil }
        return png(of: source, atMost: .max)
    }

    /// One pasteboard item for one tray item, or nil for what the keyboard cannot use.
    static func entry(for item: TrayItem, thumb: Data? = nil, text: Data? = nil) -> [String: Any]? {
        guard let type = UTType(item.uti) else { return nil }
        var entry: [String: Any] = [:]
        if type.conforms(to: .image) {
            // The card's picture is all the keyboard loads up front, so it is made small on purpose.
            guard let thumb = thumb ?? scaled(CGImageSourceCreateWithURL(item.fileURL as CFURL, nil), pixels: 320)?
                .jpegData(compressionQuality: 0.6) else { return nil }
            entry[thumbType] = thumb
        } else if type.conforms(to: .text) || type.conforms(to: .url) {
            if let text {
                entry[textType] = text   // read once: flattening HTML on every board change is slow
            } else {
                guard item.size <= maxTextBytes, let data = try? Data(contentsOf: item.fileURL),
                      let words = plainText(data, type: type),
                      !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                entry[textType] = Data(words.utf8)
            }
        } else {
            return nil
        }
        guard let meta = try? JSONEncoder().encode(Meta(id: item.id.uuidString, name: item.name, uti: item.uti)) else { return nil }
        entry[metaType] = meta
        return entry
    }

    /// The words of a text item. What is copied from Safari, Notes or Mail and saved by a shortcut is
    /// HTML or RTF, and a card of markup is no use: it goes over as the words alone.
    static func plainText(_ data: Data, type: UTType) -> String? {
        let rich: NSAttributedString.DocumentType? =
            type.conforms(to: .html) ? .html : type.conforms(to: .flatRTFD) ? .rtfd
            : type.conforms(to: .rtf) || data.starts(with: Data("{\\rtf".utf8)) ? .rtf : nil
        guard let rich else { return String(data: data, encoding: .utf8) }
        let data = rich == .html ? inert(html: data) : data
        // UTF-8 said out loud: HTML that names no charset is otherwise read as Latin-1, and Korean comes out garbled.
        let read = { try? NSAttributedString(data: data, options: [
            .documentType: rich, .characterEncoding: String.Encoding.utf8.rawValue,
        ], documentAttributes: nil).string }
        // The HTML reader is WebKit, which runs on the main thread only.
        return Thread.isMainThread ? read() : DispatchQueue.main.sync(execute: read)
    }

    /// Copied HTML with nothing left that could fetch: the reader is WebKit, and a page's markup
    /// can name pictures and stylesheets on a server, which would be asked for when it is read.
    /// Only the words are wanted, so scripts and styles go whole and every tag loses its attributes.
    static func inert(html: Data) -> Data {
        guard var text = String(data: html, encoding: .utf8) else { return Data() }
        text = text.replacingOccurrences(of: "[\u{1}\u{2}]", with: "", options: .regularExpression)
        // Comments, scripts and styles go whole; one left open runs to the end. Again until nothing
        // changes, so that removing one cannot join the halves of another.
        var before: String
        repeat {
            before = text
            for pattern in [#"(?s)<!--.*?(?:-->|\z)"#, #"(?is)<(script|style)\b.*?(?:</\1\b[^>]*>|\z)"#] {
                text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
            }
        } while text != before
        // Only tags that shape the text survive, bare; every other tag goes, and a stray "<" becomes text.
        let kept = "p|br|div|li|ul|ol|tr|td|th|table|h[1-6]|blockquote|pre|span|b|i|em|strong"
        text = text.replacingOccurrences(of: "(?i)<(/?(?:\(kept)))(?![A-Za-z0-9])[^<>]*>", with: "\u{1}$1\u{2}",
                                         options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^<>]*>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: "\u{1}", with: "<").replacingOccurrences(of: "\u{2}", with: ">")
        return Data(text.utf8)
    }

    /// A photo's PNG is several times its file; the largest size that fits `bytes` is the one returned.
    static func png(of source: CGImageSource?, atMost bytes: Int, sizes: [Int] = [4096, scaledImagePixels, 1280]) -> Data? {
        for pixels in sizes {
            if let data = scaled(source, pixels: pixels)?.pngData(), data.count <= bytes { return data }
        }
        return nil
    }

    /// Decodes straight to the smaller size, so a 48MP photo never sits in memory whole.
    private static func scaled(_ source: CGImageSource?, pixels: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard let source, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
