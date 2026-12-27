import AVFoundation
import AudioToolbox
import UIKit

/// Input view that lets the keyboard play the system key click.
private final class KeyboardView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
    var onMiss: ((CGPoint) -> Void)?

    /// A touch no key took.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if let t = touches.first { onMiss?(t.location(in: self)) }
    }
}

/// Horizontally scrolling candidates (emoticon suggestions).
private final class CandidateBar: UIScrollView {
    var onPick: ((String) -> Void)?
    private let stack = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        showsHorizontalScrollIndicator = false
        // iOS 26+ blurs content near scroll view edges; the bar sits entirely inside that band.
        if #available(iOS 26.0, *) {
            for effect in [topEdgeEffect, bottomEdgeEffect, leftEdgeEffect, rightEdgeEffect] { effect.isHidden = true }
        }
        stack.axis = .horizontal
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ items: [String]) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items {
            stack.addArrangedSubview(Self.button(item) { [weak self] in self?.onPick?(item) })
        }
        contentOffset = .zero
    }

    static func button(_ item: String, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.plain()
        // Tag as Korean so hanja use Korean (정자) glyph shapes whatever the system language is.
        config.attributedTitle = AttributedString(item, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 18), .languageIdentifier: "ko"]))
        config.baseForegroundColor = .label
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        return UIButton(configuration: config, primaryAction: UIAction { _ in action() })
    }
}

/// Expanded candidates: wrapping rows over the key area, opened with the chevron like the stock keyboard's.
private final class CandidateGrid: UIScrollView {
    var onPick: ((String) -> Void)?
    /// Room left on the first row for the chevron.
    var firstRowInset: CGFloat = 44
    private var items: [String] = [], laidOutWidth: CGFloat = 0

    func show(_ items: [String]) {
        self.items = items
        laidOutWidth = 0
        contentOffset = .zero
        setNeedsLayout()
    }

    /// Every row under the first: they are what lies over the keys while the grid rolls.
    func setRest(alpha: CGFloat) {
        for view in subviews where view.frame.minY >= 46 { view.alpha = alpha }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != laidOutWidth else { return }
        laidOutWidth = bounds.width
        subviews.forEach { $0.removeFromSuperview() }
        let rowH: CGFloat = 46, pad: CGFloat = 8
        var row: [UIButton] = [], rowW: CGFloat = 0, y: CGFloat = 0
        // Spread a finished row over the full width, as stock does; the last row stays left-aligned.
        func flush(justify: Bool) {
            let limit = bounds.width - 2 * pad - (y == 0 ? firstRowInset : 0)
            let extra = justify ? max(limit - rowW, 0) / CGFloat(max(row.count, 1)) : 0
            var x = pad
            for b in row {
                b.frame = CGRect(x: x, y: y, width: b.bounds.width + extra, height: rowH)
                x += b.bounds.width
                addSubview(b)
            }
            let line = UIView(frame: CGRect(x: 0, y: y + rowH, width: bounds.width - (y == 0 ? 0 : firstRowInset), height: 0.5))
            line.backgroundColor = .separator
            addSubview(line)
            y += rowH
            row = []
            rowW = 0
        }
        for item in items {
            let b = CandidateBar.button(item) { [weak self] in self?.onPick?(item) }
            b.sizeToFit()
            b.bounds.size.width = max(b.bounds.width, 56)
            let limit = bounds.width - 2 * pad - (y == 0 ? firstRowInset : 0)
            if !row.isEmpty, rowW + b.bounds.width > limit { flush(justify: true) }
            row.append(b)
            rowW += b.bounds.width
        }
        if !row.isEmpty { flush(justify: false) }
        contentSize = CGSize(width: bounds.width, height: y)
    }
}

final class KeyboardViewController: UIInputViewController, KeyHost {
    private static let emoticons = ["^_^", "^^", "^-^", "(^^)", "(^_^)", "(^-^)", "(^o^)", "(^_^;)", "(T_T)", "ㅠㅠ",
                                    "(>_<)", "(-_-)", "m(_ _)m", "(・∀・)", "(´・ω・`)", "＼(^o^)／", "orz"]

    private var composer = HangulComposer()
    /// The Korean layout last used comes back: 천지인 or 두벌식.
    private var mode: Mode = UserDefaults.standard.bool(forKey: "twoSet") ? .dubeol : .hangul
    private var shifted = false
    /// Shift tapped twice: stays on until shift is tapped again.
    private var capsLock = false
    private var shiftTime: TimeInterval = 0
    private let bar = CandidateBar()
    private let grid = CandidateGrid()
    /// Landscape, the grid layouts: the candidates stand between the two halves of the keys, as on the stock ten-key.
    private let side = CandidateGrid()
    private let expandButton = UIButton(type: .system)
    private var expanded = false
    private let clipboard = ClipboardPanel()
    private var keyViews: [KeyView] = []
    private var heightConstraint: NSLayoutConstraint!
    /// User dictionary: shortcut -> phrases, from Settings > General > Keyboard > Text Replacement.
    private var shortcuts: [String: [String]] = [:]

    private func loadShortcuts() {
        requestSupplementaryLexicon { [weak self] lexicon in
            var map: [String: [String]] = [:]
            // Contacts come through too, as entries that expand to themselves; skip those.
            for e in lexicon.entries where e.userInput != e.documentText {
                map[e.userInput.lowercased(), default: []].append(e.documentText)
            }
            DispatchQueue.main.async { self?.shortcuts = map }
        }
    }

    private var hanjaChain: (origin: String, done: String)?   // a name being converted one syllable at a time
    private var hanjaLearn: [String: [[String]]] = [:]   // shown hanja candidate -> pairs to remember
    private var multiTap: (label: String, index: Int, time: TimeInterval)?
    private var repeatTimer: Timer?
    private var replaceCount = 0     // characters a picked candidate replaces
    private var spaceAfterPick = false
    private let checker = UITextChecker()
    private var nextWord = NextWord()
    // A short, crisp tick on touch down. Tune style/intensity here if it feels off on device:
    // .light felt muffled, .rigid is the sharpest style.
    private let haptic = UIImpactFeedbackGenerator(style: .rigid)
    /// The app's keyboard settings: read when the keyboard comes up, when its app comes back to the
    /// front, and at each pick -- a keyboard left on screen while they changed is not shown again.
    private var settings = KeyboardClipboard.Settings() {
        didSet {
            if isViewLoaded, settings.bytes.last != oldValue.bytes.last { buildKeys() }   // the flick switches
            // The app cannot reach the keyboard's files, so it asks by counting up.
            // Each app has a keyboard process of its own, and each holds the history in memory. The
            // first to see the count erases the files; the others must drop their copy too, or the
            // next save would write the erased words back.
            let seen = UserDefaults.standard
            if settings.forgetWords != appliedWords {
                appliedWords = settings.forgetWords
                if seen.integer(forKey: "forgottenWords") != appliedWords {
                    seen.set(appliedWords, forKey: "forgottenWords")
                    nextWord.forget()
                } else {
                    nextWord = NextWord()
                }
            }
            if settings.forgetHanja != Self.appliedHanja {
                Self.appliedHanja = settings.forgetHanja
                if seen.integer(forKey: "forgottenHanja") != Self.appliedHanja {
                    seen.set(Self.appliedHanja, forKey: "forgottenHanja")
                    Hanja.forget()
                } else {
                    Hanja.reload()
                }
            }
        }
    }
    /// The erase this process's own copy of each history is level with.
    private var appliedWords = UserDefaults.standard.integer(forKey: "forgottenWords")
    /// Static like the picks it speaks for: both live as long as the process, not this controller.
    private static var appliedHanja = UserDefaults.standard.integer(forKey: "forgottenHanja")
    private struct Voice { let node: AVAudioPlayerNode, plain: AVAudioPCMBuffer, loud: AVAudioPCMBuffer }
    private let engine = AVAudioEngine()
    private var voices: [SystemSoundID: Voice] = [:]
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)

    private var proxy: UITextDocumentProxy { textDocumentProxy }

    override func loadView() {
        let v = KeyboardView(frame: .zero, inputViewStyle: .keyboard)
        v.allowsSelfSizing = true
        v.isMultipleTouchEnabled = true
        // The system drops touches on a keyboard's see-through pixels before any view is asked: the
        // gaps between the keys were dead whatever the keys' own touch areas said. A fill too faint
        // to see makes them count.
        let fill = UIView()
        fill.backgroundColor = UIColor(white: 0.5, alpha: 0.02)
        fill.isUserInteractionEnabled = false
        fill.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.addSubview(fill)
        v.onMiss = { [weak self] p in self?.trace(String(format: "miss(%.0f,%.0f)", p.x, p.y)) }
        view = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(bar)
        grid.isHidden = true
        // As on the bar: the first row sits in the band iOS 26 blurs.
        if #available(iOS 26.0, *) { grid.topEdgeEffect.isHidden = true }
        grid.onPick = { [weak self] in self?.bar.onPick?($0) }
        view.addSubview(grid)
        side.firstRowInset = 0
        side.isHidden = true
        side.backgroundColor = UIColor.label.withAlphaComponent(0.08)
        side.layer.cornerRadius = 10
        side.layer.cornerCurve = .continuous
        side.onPick = { [weak self] in self?.bar.onPick?($0) }
        view.addSubview(side)
        expandButton.tintColor = .label
        expandButton.isHidden = true
        expandButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.setExpanded(!self.expanded, animated: true)
        }, for: .touchUpInside)
        view.addSubview(expandButton)
        handBack.tintColor = .secondaryLabel
        handBack.isHidden = true
        handBack.addAction(UIAction { [weak self] _ in self?.oneHand = 0 }, for: .touchUpInside)
        view.addSubview(handBack)
        clipboard.isHidden = true
        clipboard.onInsert = { [weak self] in self?.proxy.insertText($0) }
        clipboard.onClose = { [weak self] in self?.clipboard.isHidden = true; self?.setExpanded(false) }
        clipboard.host = self
        clipboard.onSync = { [weak self] in self?.openApp() }
        clipboard.onAdd = { [weak self] in self?.openApp("clipboard-add") }
        view.addSubview(clipboard)
        bar.onPick = { [weak self] text in
            guard let self else { return }
            // An erase asked for since this keyboard came up must land before the pick is remembered.
            self.settings = KeyboardClipboard.settings
            self.feedback(for: KeySpec(kind: .text(taps: [], cycles: false)))
            self.commit()
            // After a one-syllable hanja pick ("朴준영") go straight on to the rest, and remember the finished name.
            var rest: String?
            if let learn = self.hanjaLearn[text] {
                Hanja.learn(learn)
                let tail = String(text.reversed().prefix(while: Hanja.isHangul).reversed())
                if !tail.isEmpty, text.count - tail.count == 1 { rest = tail }
                if let chain = self.hanjaChain {
                    let done = chain.done + (rest == nil ? text : String(text.dropLast(tail.count)))
                    if rest == nil, !chain.done.isEmpty { Hanja.learn([[chain.origin, done]]) }
                    self.hanjaChain = rest == nil ? nil : (chain.origin, done)
                }
            }
            for _ in 0..<self.replaceCount { self.proxy.deleteBackward() }
            self.proxy.insertText(text)
            if let rest { return self.showHanja(continuing: rest) }
            guard self.spaceAfterPick else { return self.showCandidates([]) }
            self.finishWord()
            // Off in the app's Labs settings: particles usually follow a word directly in Korean.
            // Asked at each pick: a keyboard left up while the switch was changed is not shown again, so
            // reading it when the keyboard appears kept the old answer.
            self.settings = KeyboardClipboard.settings
            guard self.settings.spacesAfterPick else { return self.showCandidates([]) }
            // A picked word is a finished word: space, then what usually follows it.
            self.proxy.insertText(" ")
            self.showCompletions()
        }
        loadShortcuts()
        NotificationCenter.default.addObserver(forName: .NSExtensionHostWillEnterForeground, object: nil, queue: .main) { [weak self] _ in
            self?.settings = KeyboardClipboard.settings
            self?.rereadClipboard()
        }
        heightConstraint = view.heightAnchor.constraint(equalToConstant: 245)
        heightConstraint.priority = .init(999)
        heightConstraint.isActive = true
        composer.twoSet = mode.isTwoSet
        buildKeys()
    }

    /// The keyboard is wider than the screen's short side. The screen's own bounds do not say:
    /// in an extension they can stay upright while the keyboard lies on its side.
    private var isLandscape: Bool {
        let b = UIScreen.main.bounds
        return view.bounds.width > min(b.width, b.height) + 1
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        heightConstraint.constant = isLandscape ? 195 : 242
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let land = isLandscape
        // The system already pads ~17pt above this view, so 36 lands the keys where stock puts them.
        let rows = mode.isTwoSet
        // Landscape, 천지인 and its kin: the function column at the left, the keys at the right at the
        // width they have upright, the candidates in the room between. No bar over the keys.
        let split = land && !rows
        let barH: CGFloat = split ? 8 : 36   // split: no bar, only the margin stock leaves over the keys
        let gapX: CGFloat = 6, gapY: CGFloat = rows ? (land ? 6 : 11) : (land ? 5 : 7), bottom: CGFloat = 0
        let (padL, padR) = handPads
        let left = view.safeAreaInsets.left + 8 + padL, right = view.safeAreaInsets.right + 8 + padR
        let w = split ? (view.bounds.width - left - right) * 0.1 : (view.bounds.width - left - right - 4 * gapX) / 5
        let h = (view.bounds.height - barH - bottom - 3 * gapY) / 4
        let chevronW: CGFloat = expandButton.isHidden ? 0 : 44
        bar.frame = CGRect(x: 0, y: 0, width: view.bounds.width - chevronW, height: barH)
        expandButton.frame = CGRect(x: view.bounds.width - 44, y: 0, width: 44, height: barH)
        grid.frame = view.bounds
        clipboard.frame = view.bounds
        view.bringSubviewToFront(grid)
        view.bringSubviewToFront(expandButton)
        KeyView.gap = CGSize(width: gapX, height: gapY)
        // Row layouts: ten units across, each key inset by half a gap, as stock lays 두벌식 out.
        let unit = keyUnit
        handBack.isHidden = oneHand == 0 || padL + padR == 0
        handBack.setImage(UIImage(systemName: oneHand == 1 ? "chevron.compact.left" : "chevron.compact.right",
                                  withConfiguration: UIImage.SymbolConfiguration(pointSize: 44, weight: .regular)), for: .normal)
        handBack.frame = CGRect(x: oneHand == 1 ? view.bounds.width - padR : 0, y: barH, width: max(padL, padR), height: view.bounds.height - barH)
        for kv in keyViews {
            let s = kv.spec
            let y = barH + CGFloat(s.row) * (h + gapY)
            if s.w > 0 {
                kv.frame = CGRect(x: view.safeAreaInsets.left + padL + s.x * unit + gapX / 2, y: y, width: s.w * unit - gapX, height: h)
            } else {
                let x = split && s.col > 0 ? view.bounds.width - right - CGFloat(5 - s.col) * (w + gapX) + gapX : left + CGFloat(s.col) * (w + gapX)
                kv.frame = CGRect(x: x, y: y, width: w,
                                  height: h * CGFloat(s.rowSpan) + gapY * CGFloat(s.rowSpan - 1))
            }
        }
        let covered = !clipboard.isHidden
        side.isHidden = !split || covered
        side.frame = CGRect(x: left + w + gapX, y: barH, width: view.bounds.width - left - right - 5 * (w + gapX), height: view.bounds.height - barH)
        if split { bar.isHidden = true; expandButton.isHidden = true }
        else if !expanded, !covered { bar.isHidden = false }
        // A touch in a gap goes to the nearer key, and one beside a short row to the key at its end.
        for kv in keyViews where kv.spec.w == 0 {
            // The grid layouts (천지인): half of each gap, and out to the edge in the outer columns.
            kv.touchOutset = UIEdgeInsets(top: kv.spec.row == 0 ? 0 : gapY / 2,
                                          left: kv.spec.col == 0 ? kv.frame.minX - padL : gapX / 2,
                                          bottom: gapY / 2,
                                          right: kv.spec.col == 4 ? view.bounds.width - padR - kv.frame.maxX : gapX / 2)
        }
        for kv in keyViews where kv.spec.w > 0 {
            let row = keyViews.filter { $0.spec.row == kv.spec.row }
            let before = row.filter { $0.frame.maxX <= kv.frame.minX }.map(\.frame.maxX).max()
            let after = row.filter { $0.frame.minX >= kv.frame.maxX }.map(\.frame.minX).min()
            kv.touchOutset = UIEdgeInsets(top: kv.spec.row == 0 ? 0 : gapY / 2,
                                          left: before.map { (kv.frame.minX - $0) / 2 } ?? kv.frame.minX - padL,
                                          bottom: gapY / 2,
                                          right: after.map { ($0 - kv.frame.maxX) / 2 } ?? view.bounds.width - padR - kv.frame.maxX)
        }
    }

    private func buildKeys() {
        keyViews.forEach { $0.removeFromSuperview() }
        keyViews = Layout.keys(for: mode, shifted: shifted, settings: settings).map { spec in
            var selected = false
            if case let .mode(m) = spec.kind { selected = m == mode }
            let kv = KeyView(spec: spec, isSelected: selected)
            kv.host = self
            view.addSubview(kv)
            return kv
        }
        applyShift()
        updateReturnKey()
        updateArrowKey()
        view.setNeedsLayout()
    }

    /// The bottom-left key only makes the tense consonant: the aspirate is a flick away.
    private var tenseOnly: Bool { settings.consonantFlick && settings.tenseButton }

    private func setMode(_ m: Mode) {
        commit()
        mode = m
        shifted = false
        capsLock = false
        composer.twoSet = m.isTwoSet
        UserDefaults.standard.set(m.isTwoSet, forKey: "twoSet")
        buildKeys()
    }

    /// 두벌식 shift relabels the keys in place: rebuilding them would cancel a key still held by the other thumb.
    private func showShift() {
        if mode.isTwoSet { applyShift() } else { buildKeys() }
    }

    private func applyShift() {
        for kv in keyViews {
            if case .shift = kv.spec.kind { kv.setSymbol(capsLock ? "capslock.fill" : shifted ? "shift.fill" : "shift") }
            if mode == .dubeol, let tense = Layout.twoSetShift[kv.spec.label] { kv.setLabel(shifted ? tense : kv.spec.label) }
        }
    }

    /// The face-mark key reads 거센소리/된소리 (the cycle order) while there is a consonant it can cycle.
    private func updateArrowKey() {
        let caption = mode == .hangul && composer.canCycle(tenseOnly: tenseOnly) ? (tenseOnly ? "된소리" : "거센소리\n된소리") : nil
        keyViews.first { if case .arrow = $0.spec.kind { return true } else { return false } }?.setCaption(caption)
    }

    /// 두벌식: a key the word being typed could go on with takes 5pt from a neighbour it could not.
    /// The middle of a key is always that key; only touches at a border change hands.
    /// Up and down it takes the whole gap between the rows, never a part of the key beyond it.
    private func updateLean() {
        var likely: Set<Character> = []
        if settings.adaptive, mode == .dubeol {
            let word = String((proxy.documentContextBeforeInput ?? "").reversed().prefix { $0.isLetter }.reversed())
            likely = Swipe.nextKeys(after: word, in: Swipe.commonJamo + nextWord.known.compactMap(Swipe.jamo))
        }
        let letters = keyViews.filter { if case .text = $0.spec.kind { return $0.spec.label.count == 1 } else { return false } }
        for row in Set(letters.map(\.spec.row)) {
            let keys = letters.filter { $0.spec.row == row }.sorted { $0.frame.minX < $1.frame.minX }
            let on = keys.map { likely.contains($0.spec.label.first!) }
            for (i, kv) in keys.enumerated() {
                let pull = { (j: Int) -> CGFloat in keys.indices.contains(j) ? CGFloat((on[i] ? 5 : 0) - (on[j] ? 5 : 0)) : 0 }
                kv.lean = (pull(i - 1), pull(i + 1))
                // The top row keeps clear of the suggestions above it.
                kv.leanY = on[i] ? (row == 0 ? 0 : KeyView.gap.height / 2, KeyView.gap.height / 2) : (0, 0)
                // In front of the other keys, so that where two keys' areas now overlap this one is hit.
                if on[i], let top = view.subviews.last(where: { $0 is KeyView }), top !== kv { view.insertSubview(kv, aboveSubview: top) }
            }
        }
    }

    private func updateReturnKey() {
        let symbol: String
        switch proxy.returnKeyType {
        case .search, .google, .yahoo: symbol = "magnifyingglass"
        case .send: symbol = "arrow.up"
        default: symbol = "return"
        }
        let enter = keyViews.first { if case .enter = $0.spec.kind { return true } else { return false } }
        enter?.setSymbol(symbol)
        // Stock: an action key (search, go, send...) is blue, and greyed out while the field is still empty.
        let usable = proxy.enablesReturnKeyAutomatically != true || proxy.hasText
        enter?.dimmed = !usable
        enter?.accent = usable && proxy.returnKeyType != .default
    }

    /// When a key was last typed here.
    private var lastKey: CFTimeInterval = 0

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        // Our own key: everything below was just done in keyUp, and each line is a round trip to the host.
        guard CACurrentMediaTime() - lastKey > 0.3 else { return }
        sync()
        updateReturnKey()
        updateArrowKey()
        updateLean()
        // Suggestions for the old cursor position are stale once text is selected.
        if proxy.selectedText?.isEmpty == false { showCandidates([]) }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // The host sizes the keyboard before our height constraint counts on first show;
        // re-adding it makes the system pick up the full height.
        heightConstraint.isActive = false
        heightConstraint.isActive = true
        // The system's edge-swipe recognizers hold back touches near the screen's sides and bottom
        // until they give up, which makes the outer keys answer late.
        freeTouches()
    }

    // MARK: Composition

    /// Drop the composition if the text before the cursor no longer ends with it
    /// (cursor moved, field cleared, another app edited the text).
    private func sync() {
        // Right after a key the host may not have caught up: its text would look wrong and a syllable
        // in the making would be dropped. Mid-burst the composer is the one that knows.
        guard CACurrentMediaTime() - lastKey > 0.3 else { return }
        if !composer.isEmpty, !(proxy.documentContextBeforeInput ?? "").hasSuffix(composer.text) {
            composer.reset()
        }
    }

    private func commit() {
        composer.reset()
        multiTap = nil
    }

    /// Mutate the composer and replace only the changed tail in the document.
    private func compose(_ change: (inout HangulComposer) -> Void) {
        sync()
        let old = Array(composer.text)
        change(&composer)
        let new = Array(composer.text)
        var p = 0
        while p < old.count, p < new.count, old[p] == new[p] { p += 1 }
        for _ in p..<old.count { proxy.deleteBackward() }
        if p < new.count { proxy.insertText(String(new[p...])) }
    }

    private func type(_ s: String) {
        if mode == .hangul || mode == .dubeol, s.count == 1, let c = s.first, HangulComposer.isJamo(c) {
            compose { $0.input(c) }
        } else {
            commit()
            proxy.insertText(s)
        }
    }

    private func backspace() {
        multiTap = nil
        sync()
        defer { lastKey = CACurrentMediaTime() }
        if composer.isEmpty { proxy.deleteBackward() } else { compose { $0.deleteLast() } }
    }

    private func showCandidates(_ items: [String], replacing count: Int = 0, space: Bool = false) {
        completionsWork?.cancel()   // whatever is shown now is newer than a lookup still waiting
        replaceCount = count
        hanjaLearn = [:]
        spaceAfterPick = space
        bar.show(items)
        grid.show(items)
        side.show(items)
        expandButton.isHidden = items.isEmpty || !clipboard.isHidden
        setExpanded(false)
        view.setNeedsLayout()
    }

    /// The chevron swaps the keys for a grid of every candidate. From the chevron itself the grid
    /// rolls down over the keys and back up, as the stock Japanese keyboard's does.
    private func setExpanded(_ on: Bool, animated: Bool = false) {
        expanded = on
        // The clipboard panel takes the whole keyboard while it is up.
        let covered = !clipboard.isHidden
        if covered { expandButton.isHidden = true }
        expandButton.setImage(UIImage(systemName: "chevron.down",
                                      withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)), for: .normal)
        let move = {
            self.grid.frame.size.height = on ? self.view.bounds.height : self.bar.frame.height
            // Just short of a half turn, so it turns back the way it came.
            self.expandButton.transform = on ? CGAffineTransform(rotationAngle: .pi * 0.999) : .identity
        }
        // Reads the state as it is by then: a second tap mid-roll must not be undone by the first one's end.
        let settle = {
            let covered = !self.clipboard.isHidden
            self.grid.isHidden = !self.expanded || covered
            self.bar.isHidden = self.expanded || covered
            self.keyViews.forEach { $0.isHidden = self.expanded || covered; $0.alpha = 1 }
            self.grid.frame = self.view.bounds
            self.grid.setRest(alpha: 1)
        }
        guard animated, !covered else { move(); return settle() }
        // Both on screen for the roll: the grid's first row stands in for the bar it grows out of.
        if grid.isHidden {
            grid.frame.size.height = bar.frame.height
            grid.layoutIfNeeded()
            grid.setRest(alpha: 0)
        }
        grid.isHidden = false
        bar.isHidden = true
        keyViews.forEach { if $0.isHidden { $0.alpha = 0; $0.isHidden = false } }
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction], animations: move) { _ in settle() }
        // The keys and the lower rows share the same space, so one is gone before the other shows:
        // opening, the keys leave first; closing, the rows do.
        let options: UIView.AnimationOptions = [.beginFromCurrentState, .allowUserInteraction]
        UIView.animate(withDuration: 0.12, delay: on ? 0 : 0.14, options: options) {
            self.keyViews.forEach { $0.alpha = on ? 0 : 1 }
        }
        UIView.animate(withDuration: 0.12, delay: on ? 0.1 : 0, options: options) {
            self.grid.setRest(alpha: on ? 1 : 0)
        }
    }

    /// Remembers the word just picked from the candidates. Words typed out by hand are not kept:
    /// only a pick says the word was one the user wanted offered.
    private func finishWord() {
        // Addresses, numbers and sign-in fields are not prose; never remember them.
        switch proxy.keyboardType ?? .default {
        case .default, .twitter, .webSearch: break
        default: return
        }
        guard (proxy.textContentType ?? nil) == nil else { return }
        nextWord.learn(from: proxy.documentContextBeforeInput ?? "")
    }

    /// The system's edge swipes sit on the views above this one. Left alone they hold a touch near
    /// the screen's sides back until they give up on it, and take it away when they do not.
    private func freeTouches() {
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        var above: UIView? = view
        while let v = above {
            v.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false; $0.delaysTouchesEnded = false; $0.cancelsTouchesInView = false }
            above = v.superview
        }
    }

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.left, .right, .bottom] }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        freeTouches()
        traced.removeAll()
        settings = KeyboardClipboard.settings
        rereadClipboard()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        traced.removeAll()
        settings = KeyboardClipboard.settings  // a pending erase drops the history before it is saved
        nextWord.save()
    }

    /// Word completion for the word being typed, from the system spelling dictionary.
    // ponytail: prefix completion only, no next-word prediction; that needs a language model.
    /// Looking words up (spell checker, dictionaries) is too slow to sit between two keystrokes:
    /// it waits for a pause in the typing, so the next touch is never stuck behind it.
    private var completionsWork: DispatchWorkItem?
    private func completionsSoon() {
        completionsWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.showCompletions() }
        completionsWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func showCompletions() {
        let word = String((proxy.documentContextBeforeInput ?? "").reversed().prefix { $0.isLetter }.reversed())
        if word.isEmpty {
            // Between words: suggest what usually follows the previous word.
            return showCandidates(nextWord.predict(after: proxy.documentContextBeforeInput ?? ""), space: true)
        }
        guard word.count < 20, let last = word.unicodeScalars.last else { return showCandidates([]) }
        let language = last.value >= 0x1100 ? "ko" : "en_US"
        let range = NSRange(location: 0, length: word.utf16.count)
        // Typo corrections first, then completions of the word as typed.
        // The user's own dictionary (iOS Text Replacement) wins over everything else.
        var found: [String] = shortcuts[word.lowercased()] ?? []
        if checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: language).location != NSNotFound {
            found += (checker.guesses(forWordRange: range, in: word, language: language) ?? []).prefix(3)
        }
        let system = checker.completions(forPartialWordRange: range, in: word, language: language) ?? []
        // Words the user has typed before come ahead of the system dictionary.
        for c in nextWord.complete(word) + system where !found.contains(c) {
            found.append(c)
        }
        showCandidates(Array(found.filter { $0 != word }.prefix(8)), replacing: word.count, space: true)
    }

    /// Hanja for the selection if there is one, else for the Hangul that ends the space-delimited block before
    /// the cursor. `continuing` is the Hangul left after a one-syllable pick, so a name converts one character at a time.
    private func showHanja(continuing rest: String? = nil) {
        var block = rest ?? proxy.selectedText ?? ""
        let selected = rest == nil && !block.isEmpty
        if selected {
            commit()
        } else if rest == nil {
            let run = (proxy.documentContextBeforeInput ?? "").reversed().prefix { !$0.isWhitespace }.prefix(20)
            block = String(run.prefix(while: Hanja.isHangul).reversed())
        }
        let found = Hanja.candidates(for: block)
        showCandidates(found.map(\.text), replacing: selected ? 0 : block.count)
        hanjaLearn = Dictionary(found.map { ($0.text, $0.learn) }, uniquingKeysWith: { a, _ in a })
        if rest == nil { hanjaChain = (block, "") }
    }

    /// Stock sounds (letter / delete / modifier) and haptic need Full Access; without it only the plain click plays.
    private func feedback(for spec: KeySpec) {
        guard hasFullAccess else { return UIDevice.current.playInputClick() }
        let sound: SystemSoundID
        switch spec.kind {
        case .text, .arrow: sound = 1123   // key_press_click; 1104 (Tock) sounded dull
        case .backspace: sound = 1155
        default: sound = 1156
        }
        play(sound)
        guard settings.haptic > 0 else { return }
        // The top step is the heaviest tap there is; the ones below are the crisp one, softer.
        if settings.haptic == 4 {
            heavy.impactOccurred(intensity: 1)
        } else {
            haptic.impactOccurred(intensity: [0, 0.3, 0.5, 0.7][settings.haptic])
        }
        haptic.prepare()
    }

    /// Step 3 is the stock sound itself, which has no volume. Every other step is the same file played
    /// here: quieter below, amplified above. Where that cannot be set up the stock sound plays as it is.
    private func play(_ sound: SystemSoundID) {
        guard settings.sound > 0 else { return }
        guard settings.sound != 3, let voice = voice(for: sound) else { return AudioServicesPlaySystemSound(sound) }
        voice.node.volume = [0, 0.15, 0.4, 1, 1][settings.sound]
        voice.node.scheduleBuffer(settings.sound == 4 ? voice.loud : voice.plain, at: nil, options: .interrupts)
        voice.node.play()
    }

    private func voice(for sound: SystemSoundID) -> Voice? {
        if let voice = voices[sound] { return voice }
        let name = [1123: "key_press_click", 1155: "key_press_delete"][sound] ?? "key_press_modifier"
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: "/System/Library/Audio/UISounds/\(name).caf")),
              let plain = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              let loud = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: plain)) != nil, let from = plain.floatChannelData, let to = loud.floatChannelData
        else { return nil }
        // Louder than the file: every sample scaled up, held inside what a speaker takes.
        loud.frameLength = plain.frameLength
        for channel in 0..<Int(plain.format.channelCount) {
            for frame in 0..<Int(plain.frameLength) {
                to[channel][frame] = max(-1, min(1, from[channel][frame] * 2.5))
            }
        }
        // Ambient: over whatever is playing, and silent with the ring switch, as a key click is.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: plain.format)
        if !engine.isRunning, (try? engine.start()) == nil { return nil }
        let voice = Voice(node: node, plain: plain, loud: loud)
        voices[sound] = voice
        return voice
    }

    /// Shift applies to one character.
    private func unshift() {
        if shifted, !capsLock { shifted = false; showShift() }
    }

    // MARK: KeyHost

    // MARK: Slide typing

    private var slidePath: [CGPoint] = [], slideKeys: [Character] = [], slideLength: CGFloat = 0, sliding = false
    /// The key the last finger came down on: the only one whose moves can become a slide.
    private var slideOwner = ""

    private var keyUnit: CGFloat {
        (view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right - handPads.0 - handPads.1) / 10
    }

    // MARK: One-handed

    /// 0: full width. 1: keys pushed to the left, for a left thumb. 2: to the right.
    /// The system's own one-handed switch (held globe key) only reaches Apple's keyboards, so this
    /// one has its own: the ^_^ key flicked left or right, and the arrow in the gap to go back.
    private var oneHand = UserDefaults.standard.integer(forKey: "oneHand") {
        didSet {
            UserDefaults.standard.set(oneHand, forKey: "oneHand")
            view.setNeedsLayout()
        }
    }
    private let handBack = UIButton(type: .system)

    /// The room left empty beside the keys, as stock leaves it: about a fifth of the width. Portrait only.
    private var handPads: (CGFloat, CGFloat) {
        let gap = oneHand == 0 || isLandscape ? 0 : view.bounds.width * 0.2
        return (oneHand == 2 ? gap : 0, oneHand == 1 ? gap : 0)
    }

    /// The 두벌식 letter keys, by what they type.
    private var jamoCenters: [Character: CGPoint] {
        var out: [Character: CGPoint] = [:]
        for kv in keyViews {
            if case .text = kv.spec.kind, kv.spec.label.count == 1, let c = kv.spec.label.first, HangulComposer.isJamo(c) {
                out[c] = kv.center
            }
        }
        return out
    }

    func keyDragged(_ spec: KeySpec, to point: CGPoint) -> Bool {
        // One finger's path only: two thumbs on two keys, their moves taken together, looked like a
        // slide between the keys and both keys were lost.
        guard settings.swipe, mode == .dubeol, spec.label == slideOwner, case .text = spec.kind,
              let first = spec.label.first, jamoCenters[first] != nil else { return false }
        if slidePath.isEmpty { slidePath = [jamoCenters[first]!]; slideKeys = [first] }
        slideLength += hypot(point.x - slidePath[slidePath.count - 1].x, point.y - slidePath[slidePath.count - 1].y)
        slidePath.append(point)
        if let over = jamoCenters.first(where: { abs($0.value.x - point.x) < keyUnit / 2 && abs($0.value.y - point.y) < keyUnit / 2 })?.key,
           over != slideKeys.last { slideKeys.append(over) }
        // Three keys and two key widths: more than a flick up, which reaches the row above at most.
        if !sliding, slideKeys.count >= 3, slideLength > keyUnit * 2 { sliding = true }
        if sliding { drawTrail() }
        return sliding
    }

    /// The streak that follows the finger, as on the stock keyboard: widest at the finger, thinning
    /// to nothing behind it, and catching up when the finger stops.
    private let trail = CAShapeLayer()
    private var trailPoints: [(point: CGPoint, time: CFTimeInterval)] = []
    private var trailLink: CADisplayLink?
    private static let trailLife: CFTimeInterval = 0.4

    private func drawTrail() {
        trailPoints.append((slidePath[slidePath.count - 1], CACurrentMediaTime()))
        guard trailLink == nil else { return }
        trail.fillColor = UIColor.label.withAlphaComponent(0.32).cgColor
        view.layer.addSublayer(trail)   // above keys laid out since
        trailLink = CADisplayLink(target: self, selector: #selector(stepTrail))
        trailLink?.add(to: .main, forMode: .common)
    }

    @objc private func stepTrail() {
        let now = CACurrentMediaTime()
        trailPoints.removeAll { now - $0.time > Self.trailLife }
        guard trailPoints.count > 1 else {
            trail.path = nil
            if !sliding { trailLink?.invalidate(); trailLink = nil; trailPoints = [] }
            return
        }
        // One edge out along the path and the other back, each point as far from the line as it is young.
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in trailPoints.indices {
            let a = trailPoints[max(i - 1, 0)].point, b = trailPoints[min(i + 1, trailPoints.count - 1)].point
            let d = max(hypot(b.x - a.x, b.y - a.y), 0.001)
            let half = 5.5 * CGFloat(1 - (now - trailPoints[i].time) / Self.trailLife)
            let n = CGPoint(x: -(b.y - a.y) / d * half, y: (b.x - a.x) / d * half), p = trailPoints[i].point
            left.append(CGPoint(x: p.x + n.x, y: p.y + n.y))
            right.append(CGPoint(x: p.x - n.x, y: p.y - n.y))
        }
        let path = UIBezierPath()
        path.move(to: left[0])
        (left.dropFirst() + right.reversed()).forEach(path.addLine)
        path.close()
        if let head = trailPoints.last {
            let r = 5.5 * CGFloat(1 - (now - head.time) / Self.trailLife)
            path.append(UIBezierPath(arcCenter: head.point, radius: r, startAngle: 0, endAngle: .pi * 2, clockwise: true))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trail.path = path.cgPath
        CATransaction.commit()
    }

    func keyDragEnded(_ spec: KeySpec) -> Bool {
        guard spec.label == slideOwner else { return false }
        defer { slidePath = []; slideLength = 0; sliding = false }
        guard sliding else { return false }
        let centers = jamoCenters
        var words: [String: Double] = [:]
        for key in Swipe.startKeys(slidePath[0], centers: centers, unit: keyUnit) {
            for (lower, upper) in Swipe.ranges(startingOn: key) {
                for word in Hanja.words(from: lower, upTo: upper) where word.count <= 6 { words[word] = 0 }
            }
        }
        for word in Swipe.common { words[word] = 0.25 }
        for word in nextWord.known { words[word] = 0.3 }   // everything the user has typed before
        let found = Swipe.decode(slidePath, centers: centers, unit: keyUnit, words: words)
        guard let best = found.first else { return true }
        commit()
        // A slid word is a whole word: it brings its own space, as on the stock keyboard.
        if let last = proxy.documentContextBeforeInput?.last, !last.isWhitespace { proxy.insertText(" ") }
        proxy.insertText(best)
        showCandidates(Array(found.dropFirst()), replacing: best.count)
        return true
    }

    func keyDown(_ spec: KeySpec) {
        feedback(for: spec)
        heldFired = false
        slidePath = []; slideLength = 0; sliding = false
        slideOwner = spec.label
        if case .backspace = spec.kind {
            backspace()
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
                self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in self?.backspace() }
            }
        } else if case .clipboard = spec.kind {
            // Held: straight to the app's clipboard board. A tap shows the cards here.
            held(spec) { $0.openApp() }
        } else if case .shift = spec.kind, settings.capsLockHold {
            // Held: locked, until shift is tapped again.
            held(spec) { $0.capsLock = true; $0.shifted = true; $0.showShift() }
        } else if case .arrow = spec.kind {
            // Held: the other Korean layout.
            held(spec) { $0.setMode($0.mode.isTwoSet ? .hangul : .dubeol); $0.showCompletions() }
        } else if case .mode(.hangul) = spec.kind {
            // Held: 두벌식. A tap is 천지인.
            held(spec) { $0.setMode(.dubeol); $0.showCompletions() }
        }
    }

    private func held(_ spec: KeySpec, _ action: @escaping (KeyboardViewController) -> Void) {
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.heldFired = true
            self.feedback(for: spec)
            action(self)
        }
    }

    /// Set once a held key has done its long-press action, so lifting the finger does not also do its tap.
    private var heldFired = false

    /// Keyboards have no `UIApplication.shared`; the one up the responder chain opens the URL.
    /// Back from the app, or shown again: the open clipboard screen shows what the app has handed over since.
    private func rereadClipboard() {
        if !clipboard.isHidden { clipboard.reload(fullAccess: hasFullAccess) }
    }

    private func openApp(_ screen: String = "clipboard") {
        guard let url = URL(string: "islandtray://\(screen)") else { return }
        var responder: UIResponder? = self
        while let r = responder {
            if let app = r as? UIApplication { return app.open(url, options: [:], completionHandler: nil) }
            responder = r.next
        }
    }

    func cursorMode(_ on: Bool) {
        if on { commit(); haptic.impactOccurred(intensity: 1) }
        UIView.animate(withDuration: 0.15) { self.keyViews.forEach { $0.setBlank(on) } }
        if !on { showCompletions() }
    }

    func moveCursor(by offset: Int) {
        // ponytail: offset counts UTF-16 units, so an emoji takes two steps; walk grapheme clusters if that bothers.
        proxy.adjustTextPosition(byCharacterOffset: offset)
    }

    /// Up/down for the space trackpad. Keyboards only get a character-offset API, so lines are found from the text.
    // ponytail: only real line breaks are visible here; inside a soft-wrapped paragraph a "line" is assumed to be
    // `wrap` characters, so the column drifts. The host's real layout isn't available to an extension.
    func moveCursor(lines: Int) {
        let wrap = 20
        for _ in 0..<abs(lines) {
            let before = proxy.documentContextBeforeInput ?? "", after = proxy.documentContextAfterInput ?? ""
            let col = before.reversed().prefix { !$0.isNewline }.count
            let rest = String(after.prefix { !$0.isNewline })
            var chars = ""
            if lines < 0 {
                if col >= wrap {
                    chars = String(before.suffix(wrap))
                } else {
                    // To the same column of the previous line, or to the line start when there is none.
                    let above = before.dropLast(col)
                    let prev = above.dropLast().reversed().prefix { !$0.isNewline }.count
                    chars = String(before.suffix(above.isEmpty ? col : col + 1 + max(prev % wrap - col, 0)))
                }
            } else if rest.count >= wrap {
                chars = String(rest.prefix(wrap))
            } else {
                let below = after.dropFirst(rest.count)
                chars = rest + (below.isEmpty ? "" : String(below.prefix(1 + min(col % wrap, below.dropFirst().prefix { !$0.isNewline }.count))))
            }
            guard !chars.isEmpty else { return }
            proxy.adjustTextPosition(byCharacterOffset: (lines < 0 ? -1 : 1) * chars.utf16.count)
        }
    }

    func keyCancelled(_ spec: KeySpec) {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    // ponytail: a record of the last touches, to see on a real device where a key goes missing.
    // Typed into the text field by flicking ^_^ down. Remove once fast typing is settled.
    private var traced: [String] = []
    func trace(_ what: String) {
        // It names the keys pressed: never in a password field, and gone when the keyboard goes away.
        guard proxy.isSecureTextEntry != true else { return traced.removeAll() }
        traced.append("\(Int(CACurrentMediaTime() * 1000) % 100_000)\(what)")
        if traced.count > 150 { traced.removeFirst() }
    }

    func keyUp(_ spec: KeySpec, flick: Dir?) {
        keyCancelled(spec)
        if case .arrow = spec.kind, flick == .south { return proxy.insertText(traced.joined(separator: " ")) }
        let started = CACurrentMediaTime()
        defer { lastKey = CACurrentMediaTime(); trace(String(format: "=%.0fms", (lastKey - started) * 1000)) }
        if heldFired { heldFired = false; return }
        // Flicked up: the keyboard's settings, which live in the app.
        if case .clipboard = spec.kind, flick == .north { return openApp("keyboard-settings") }
        // Flicked sideways: the keys move to that side for one thumb.
        if case .arrow = spec.kind, flick == .west || flick == .east { oneHand = flick == .west ? 1 : 2; return }
        var keepBar = false
        defer { if !keepBar { completionsSoon() }; updateArrowKey(); updateReturnKey(); updateLean() }

        if case .arrow = spec.kind, flick == .north {
            multiTap = nil
            showHanja()
            keepBar = true
            return
        }
        if let flick, let s = spec.flicks[flick] {
            multiTap = nil
            type(s)
            unshift()
            return
        }
        switch spec.kind {
        case let .text(taps, cycles):
            guard cycles, taps.count > 1 else {
                multiTap = nil
                type(mode == .dubeol && shifted ? Layout.twoSetShift[taps[0]] ?? taps[0] : taps[0])
                unshift()
                return
            }
            let now = CACurrentMediaTime()
            var index = 0
            if let m = multiTap, m.label == spec.label, now - m.time < 1 {
                proxy.deleteBackward()
                index = (m.index + 1) % taps.count
            } else {
                commit()
            }
            proxy.insertText(taps[index])
            multiTap = (spec.label, index, now)
        case .arrow:
            multiTap = nil
            sync()
            if mode == .hangul, composer.canCycle(tenseOnly: tenseOnly) {   // 두벌식 has every consonant on a key
                compose { $0.cycleLast(tenseOnly: self.tenseOnly) }
            } else {
                showCandidates(Self.emoticons)
                keepBar = true
            }
        case .backspace:
            break // handled on key down
        case .space:
            commit()
            proxy.insertText(" ")
        case .enter:
            guard proxy.enablesReturnKeyAutomatically != true || proxy.hasText else { break }
            commit()
            proxy.insertText("\n")
        case .clipboard:
            // Island Tray's clipboard board as cards, in place of the keys.
            commit()
            clipboard.reload(fullAccess: hasFullAccess)
            clipboard.isHidden = false
            showCandidates([])
            keepBar = true
        case .shift:
            // Stock: a second tap right after the first locks it; a tap while locked lets go.
            let now = CACurrentMediaTime()
            if capsLock {
                capsLock = false
                shifted = false
            } else if shifted, settings.capsLock, now - shiftTime < 0.4 {
                capsLock = true
            } else {
                shifted.toggle()
            }
            shiftTime = now
            showShift()
        case let .mode(m):
            commit()
            if m != mode { setMode(m) }
        }
    }
}
