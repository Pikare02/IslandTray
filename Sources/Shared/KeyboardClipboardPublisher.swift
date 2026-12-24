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
    /// All originals together; they are rewritten on every board change.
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
            var entries: [[String: Any]] = [], budget = maxTotalBytes
            for item in newest where entries.count < maxCards {
                guard let entry = entry(for: item) else { continue }
                let bytes = entry.values.reduce(0) { $0 + (($1 as? Data)?.count ?? 0) }
                guard bytes <= budget else { continue }
                entries.append(entry)
                budget -= bytes
            }
            // The switch may have gone off while the files were being read.
            guard TraySettings().flickKeyboardEnabled else { return }
            UIPasteboard(name: pasteboardName, create: true)?.items = entries
        }
    }

    static func unpublish() { queue.async { UIPasteboard.remove(withName: pasteboardName) } }

    /// One pasteboard item for one tray item, or nil for what the keyboard cannot use.
    static func entry(for item: TrayItem) -> [String: Any]? {
        guard let type = UTType(item.uti) else { return nil }
        var uti = item.uti
        var entry: [String: Any] = [:]
        if type.conforms(to: .image) {
            // Nearly every photo goes over as it is; only an oversized one becomes a 2048px JPEG.
            if item.size <= maxImageBytes, let data = try? Data(contentsOf: item.fileURL) {
                entry[uti] = data
            } else if let data = scaledJPEG(item.fileURL, pixels: scaledImagePixels, quality: 0.85) {
                uti = UTType.jpeg.identifier
                entry[uti] = data
            } else {
                return nil
            }
            // The card's picture is all the keyboard loads up front, so it is made small on purpose.
            entry[thumbType] = scaledJPEG(item.fileURL, pixels: 320, quality: 0.6)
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
        guard let meta = try? JSONEncoder().encode(Meta(name: item.name, uti: uti)) else { return nil }
        entry[metaType] = meta
        return entry
    }

    /// Decodes straight to the smaller size, so a 48MP photo never sits in memory whole.
    private static func scaledJPEG(_ url: URL, pixels: Int, quality: CGFloat) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: quality)
    }
}
