import UIKit

/// The clipboard key's screen: Island Tray's clipboard board as a row of cards over the key area.
/// A text card types its text; an image card goes to the system clipboard to be pasted.
final class ClipboardPanel: UIView {
    var onInsert: ((String) -> Void)?
    var onClose: (() -> Void)?
    /// Brings Island Tray forward: only the app can hand its board over again and sync with iCloud.
    var onSync: (() -> Void)?
    /// Brings Island Tray forward to put what the phone has copied on its board: a keyboard cannot write there.
    var onAdd: (() -> Void)?
    /// Sounds, haptics and the repeating delete are the keyboard's own.
    weak var host: KeyHost?

    private static let closeKey = KeySpec(symbol: "keyboard", kind: .shift, isFunction: true)
    private static let pasteKey = KeySpec(symbol: "doc.on.clipboard", kind: .shift, isFunction: true)
    private static let syncKey = KeySpec(symbol: "arrow.triangle.2.circlepath", kind: .shift, isFunction: true)
    private static let deleteKey = KeySpec(symbol: "delete.backward", kind: .backspace, isFunction: true)
    private static let textTag = 1
    private static let cardKey = KeySpec(kind: .text(taps: [], cycles: false))

    private let scroll = UIScrollView()
    private let message = UILabel()
    private let status = UILabel()
    private let close = ClipboardPanel.barButton(closeKey)
    /// Adds what the phone itself has copied (text, a picture, a file) to Island Tray's board.
    private let paste = ClipboardPanel.barButton(pasteKey)
    private let sync = ClipboardPanel.barButton(syncKey)
    private let delete = ClipboardPanel.barButton(deleteKey)
    private var cards: [KeyboardClipboard.Card] = []
    /// Shown over a card that is held; tapping it removes the card.
    private let erase: UIButton = {
        var config = UIButton.Configuration.filled()
        config.title = "지우기"
        config.image = UIImage(systemName: "trash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13))
        config.imagePadding = 4
        config.baseBackgroundColor = .systemRed
        config.cornerStyle = .capsule
        return UIButton(configuration: config)
    }()
    private var erasing: Int?
    /// The cards' views, in the order of `cards`. Not `scroll.subviews`: a scroll view keeps views of its own there.
    private var cardViews: [UIView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        if #available(iOS 26.0, *) {
            for effect in [scroll.topEdgeEffect, scroll.bottomEdgeEffect, scroll.leftEdgeEffect, scroll.rightEdgeEffect] { effect.isHidden = true }
        }
        for label in [message, status] {
            label.textAlignment = .center
            label.textColor = .secondaryLabel
            label.numberOfLines = 0
            label.font = .systemFont(ofSize: 14)
        }
        status.font = .systemFont(ofSize: 13)
        status.numberOfLines = 1
        status.adjustsFontSizeToFitWidth = true
        close.addAction(UIAction { [weak self] _ in
            self?.host?.keyDown(Self.closeKey)
            self?.onClose?()
        }, for: .touchUpInside)
        delete.addAction(UIAction { [weak self] _ in self?.host?.keyDown(Self.deleteKey) }, for: .touchDown)
        delete.addAction(UIAction { [weak self] _ in self?.host?.keyCancelled(Self.deleteKey) },
                         for: [.touchUpInside, .touchUpOutside, .touchCancel])
        sync.accessibilityLabel = "동기화"
        sync.addAction(UIAction { [weak self] _ in
            self?.host?.keyDown(Self.closeKey)
            self?.onSync?()
        }, for: .touchUpInside)
        paste.accessibilityLabel = "클립보드에 추가"
        paste.addAction(UIAction { [weak self] _ in
            self?.host?.keyDown(Self.closeKey)
            self?.onAdd?()
        }, for: .touchUpInside)
        toast.textAlignment = .center
        toast.textColor = .white
        toast.font = .systemFont(ofSize: 20, weight: .semibold)
        toast.numberOfLines = 0
        toast.backgroundColor = UIColor(white: 0, alpha: 0.78)
        toast.layer.cornerRadius = 16
        toast.layer.cornerCurve = .continuous
        toast.clipsToBounds = true
        toast.alpha = 0
        erase.addAction(UIAction { [weak self] _ in
            guard let self, let i = self.erasing, self.cards.indices.contains(i) else { return }
            self.host?.keyDown(Self.cardKey)
            KeyboardClipboard.delete(self.cards[i])
            let at = self.scroll.contentOffset
            self.reload(fullAccess: true)
            self.scroll.contentOffset = at
            self.flash("지웠습니다")
        }, for: .touchUpInside)
        [scroll, message, status, close, paste, sync, delete, toast].forEach(addSubview)
    }

    private let toast = UILabel()

    /// A result, shown large over the cards for a moment and then gone.
    private func flash(_ text: String) {
        toast.text = text
        let fit = toast.sizeThatFits(CGSize(width: bounds.width - 96, height: .greatestFiniteMagnitude))
        toast.bounds.size = CGSize(width: fit.width + 48, height: fit.height + 32)
        toast.center = CGPoint(x: scroll.frame.midX, y: scroll.frame.midY)
        toast.layer.removeAllAnimations()
        toast.alpha = 1
        UIView.animate(withDuration: 0.35, delay: 1.3, options: .allowUserInteraction) { self.toast.alpha = 0 }
    }

    required init?(coder: NSCoder) { fatalError() }

    private static func barButton(_ spec: KeySpec) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: spec.symbol ?? "", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20))
        config.baseForegroundColor = .label
        config.background.backgroundColor = Palette.function
        config.background.cornerRadius = 10
        return UIButton(configuration: config)
    }

    /// Read the board again; called each time the panel opens.
    /// While the screen is up it follows the app's list: a shortcut, or the app in Split View, can
    /// change it under an open keyboard, and a pasteboard tells another process nothing.
    // ponytail: asks for the change count once a second while shown; no cross-process notification exists.
    private var watch: Timer?
    private var seen = 0
    private var fullAccess = false
    override var isHidden: Bool {
        didSet {
            watch?.invalidate()
            watch = isHidden ? nil : Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                guard let self, self.erasing == nil, KeyboardClipboard.changeCount != self.seen else { return }
                let at = self.scroll.contentOffset
                self.reload(fullAccess: self.fullAccess)
                self.layoutIfNeeded()
                self.scroll.contentOffset.x = min(at.x, max(0, self.scroll.contentSize.width - self.scroll.bounds.width))
            }
        }
    }

    func reload(fullAccess: Bool) {
        self.fullAccess = fullAccess
        seen = KeyboardClipboard.changeCount
        let found = fullAccess ? KeyboardClipboard.cards() : nil
        cards = found ?? []
        status.text = "Island Tray 클립보드"
        if !fullAccess {
            message.text = "설정 > 일반 > 키보드 > 키보드 > 휙 한글에서\n「전체 접근 허용」을 켜면 클립보드를 불러옵니다."
        } else if found == nil {
            message.text = "Island Tray 앱의 설정 > 실험실에서\n「한국어 플릭 키보드」를 켜 주세요."
        } else {
            message.text = cards.isEmpty ? "Island Tray 클립보드에 텍스트나 이미지가 없습니다." : nil
        }
        erasing = nil
        cardViews.forEach { $0.removeFromSuperview() }
        erase.removeFromSuperview()
        cardViews = []
        for (i, card) in cards.enumerated() {
            let view = Self.cardView(card)
            view.addAction(UIAction { [weak self] _ in self?.pick(i) }, for: .touchUpInside)
            view.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
            scroll.addSubview(view)
            cardViews.append(view)
        }
        scroll.contentOffset = .zero
        setNeedsLayout()
    }

    @objc private func held(_ press: UILongPressGestureRecognizer) {
        guard press.state == .began, let card = press.view,
              let i = cardViews.firstIndex(of: card) else { return }
        host?.keyDown(Self.cardKey)
        erasing = i
        erase.sizeToFit()
        erase.center = card.center
        scroll.addSubview(erase)
    }

    private func pick(_ i: Int) {
        // A tap elsewhere puts the erase button away.
        if erasing != nil {
            erasing = nil
            return erase.removeFromSuperview()
        }
        host?.keyDown(Self.cardKey)
        let card = cards[i]
        if let text = card.text {
            onInsert?(text)
        } else {
            flash(KeyboardClipboard.copyToSystem(card) ? "복사했습니다\n입력란에서 붙여넣기 하세요" : "복사하지 못했습니다")
        }
    }

    private static func cardView(_ card: KeyboardClipboard.Card) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.background.backgroundColor = Palette.letter
        config.background.cornerRadius = 12
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10)
        if card.text != nil {
            // Drawn by a label below: a button title cannot both wrap and truncate at the card's height.
        } else if let image = card.thumbnail {
            config.background.image = image
            config.background.imageContentMode = .scaleAspectFill
        } else {
            config.image = UIImage(systemName: "photo")
            config.imagePlacement = .top
            config.imagePadding = 6
            config.title = card.name
            config.baseForegroundColor = .secondaryLabel
        }
        let button = UIButton(configuration: config)
        if let text = card.text {
            let label = UILabel()
            label.tag = textTag
            label.numberOfLines = 0
            label.lineBreakMode = .byTruncatingTail
            // Tagged Korean for the same reason as the candidate bar: hanja keep their Korean shapes.
            label.attributedText = NSAttributedString(string: String(text.prefix(400)), attributes: [
                .font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.label, .languageIdentifier: "ko"])
            button.addSubview(label)
        }
        button.clipsToBounds = true
        button.layer.cornerRadius = 12
        button.layer.cornerCurve = .continuous
        return button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let pad: CGFloat = 8, barH: CGFloat = 42, keyW: CGFloat = 64
        let left = safeAreaInsets.left + pad, right = bounds.width - safeAreaInsets.right - pad
        let cardH = bounds.height - barH - 3 * pad
        scroll.frame = CGRect(x: 0, y: pad, width: bounds.width, height: cardH)
        message.frame = scroll.frame.insetBy(dx: 24, dy: 0)
        // Wide enough to read a few lines, narrow enough that the next card shows it scrolls.
        let cardW = min(170, (bounds.width - 3 * pad) / 2.3)
        for (i, view) in cardViews.enumerated() {
            view.frame = CGRect(x: left + CGFloat(i) * (cardW + pad), y: 0, width: cardW, height: cardH)
            if let label = view.viewWithTag(Self.textTag) {
                // Top-aligned: as tall as the text needs, up to the card.
                let box = view.bounds.insetBy(dx: 10, dy: 10)
                label.frame = CGRect(x: box.minX, y: box.minY, width: box.width, height: min(box.height, label.sizeThatFits(box.size).height))
            }
        }
        scroll.contentSize = CGSize(width: left + CGFloat(cardViews.count) * (cardW + pad) + safeAreaInsets.right, height: cardH)
        let y = bounds.height - barH - pad
        close.frame = CGRect(x: left, y: y, width: keyW, height: barH)
        delete.frame = CGRect(x: right - keyW, y: y, width: keyW, height: barH)
        paste.frame = CGRect(x: close.frame.maxX + pad, y: y, width: keyW, height: barH)
        sync.frame = CGRect(x: paste.frame.maxX + pad, y: y, width: keyW, height: barH)
        status.frame = CGRect(x: sync.frame.maxX + pad, y: y, width: delete.frame.minX - sync.frame.maxX - 2 * pad, height: barH)
    }
}
