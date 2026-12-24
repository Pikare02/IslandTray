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
    private static let queue = DispatchQueue(label: "com.pikare.islandtray.keyboard-clipboard", qos: .utility)

    static func publish(_ items: [TrayItem]) {
        guard TraySettings().flickKeyboardEnabled else { return }
        let newest = items.filter { $0.boardOrTray == .clipboard }.sorted { $0.addedAt > $1.addedAt }
        queue.async {
            let before = publishedIDs()
            // What each original out there weighs, by card: a PNG is not the size of its file.
            var sizes = TraySettings.store.dictionary(forKey: recordKey) as? [String: Int] ?? [:]
            var entries: [[String: Any]] = [], kept = Set<String>(), budget = maxTotalBytes
            for item in newest where entries.count < maxCards {
                guard let entry = entry(for: item) else { continue }
                let id = item.id.uuidString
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
            UIPasteboard(name: pasteboardName, create: true)?.items = entries
            TraySettings.store.set(sizes.filter { kept.contains($0.key) }, forKey: recordKey)
        }
    }

    /// Hands the keyboard its switches. Nothing private in them, so they stay when the board is erased.
    static func publishSettings() {
        UIPasteboard(name: settingsName, create: true)?
            .setData(Data([TraySettings().keyboardSpacesAfterPick ? 1 : 0]), forPasteboardType: spaceAfterPickType)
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

    /// Nearly every photo goes over as it is; only an oversized one becomes a 2048px JPEG.
    private static func original(of item: TrayItem) -> (String, Data)? {
        let png = UTType.png.identifier
        // A GIF stays a GIF: as a PNG it would stop moving.
        if TraySettings().keyboardPastesPNG, item.uti != png, item.uti != UTType.gif.identifier {
            if let data = self.png(of: item.fileURL, atMost: maxImageBytes) { return (png, data) }
        }
        if item.size <= maxImageBytes, let data = try? Data(contentsOf: item.fileURL) { return (item.uti, data) }
        return scaled(item.fileURL, pixels: scaledImagePixels)?.jpegData(compressionQuality: 0.85).map { (UTType.jpeg.identifier, $0) }
    }

    /// One pasteboard item for one tray item, or nil for what the keyboard cannot use.
    static func entry(for item: TrayItem) -> [String: Any]? {
        guard let type = UTType(item.uti) else { return nil }
        var entry: [String: Any] = [:]
        if type.conforms(to: .image) {
            // The card's picture is all the keyboard loads up front, so it is made small on purpose.
            guard let thumb = scaled(item.fileURL, pixels: 320)?.jpegData(compressionQuality: 0.6) else { return nil }
            entry[thumbType] = thumb
        } else if type.conforms(to: .text) || type.conforms(to: .url) {
            guard item.size <= maxTextBytes, let data = try? Data(contentsOf: item.fileURL) else { return nil }
            let text: String?
            if type.conforms(to: .rtf) {
                text = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                               documentAttributes: nil).string
            } else if type.conforms(to: .html) {
                return nil   // needs WebKit on the main thread to flatten; not worth it here
            } else {
                text = String(data: data, encoding: .utf8)
            }
            guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            entry[textType] = Data(text.utf8)
        } else {
            return nil
        }
        guard let meta = try? JSONEncoder().encode(Meta(id: item.id.uuidString, name: item.name, uti: item.uti)) else { return nil }
        entry[metaType] = meta
        return entry
    }

    /// A photo's PNG is several times its file; the largest size that fits `bytes` is the one returned.
    static func png(of url: URL, atMost bytes: Int) -> Data? {
        for pixels in [4096, scaledImagePixels, 1280] {
            if let data = scaled(url, pixels: pixels)?.pngData(), data.count <= bytes { return data }
        }
        return nil
    }

    /// Decodes straight to the smaller size, so a 48MP photo never sits in memory whole.
    private static func scaled(_ url: URL, pixels: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
