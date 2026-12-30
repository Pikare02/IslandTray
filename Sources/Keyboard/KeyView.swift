import UIKit

enum Palette {
    static let disabled = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.34) : UIColor(white: 1, alpha: 0.55) }
    static let accent = UIColor(red: 52 / 255, green: 120 / 255, blue: 244 / 255, alpha: 1)   // measured on the stock keyboard
    static let letter = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.16) : .white }
    // Current iOS draws function keys the same as letter keys (measured on the stock Japanese flick keyboard).
    static let function = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.16) : .white }
    static let pressed = UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.30) : UIColor(red: 0.78, green: 0.79, blue: 0.82, alpha: 1)
    }
    /// The mode key of the layout currently shown.
    static let selected = UIColor {
        $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.063) : UIColor(red: 0.89, green: 0.90, blue: 0.92, alpha: 1)
    }
    // Opaque so a petal fully covers the key underneath it.
    /// The arm under the finger while the long-press cross is up.
    static let petalLit = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.39, alpha: 1) : UIColor(red: 0.84, green: 0.85, blue: 0.88, alpha: 1) }
    static let petal = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.33, alpha: 1) : .white }
}

protocol KeyHost: AnyObject {
    func keyDown(_ spec: KeySpec)
    func keyUp(_ spec: KeySpec, flick: Dir?)
    func cursorMode(_ on: Bool)
    func moveCursor(by offset: Int)
    func moveCursor(lines: Int)
    func keyCancelled(_ spec: KeySpec)
    /// The finger moved, to `point` in the keyboard's own view. True once the touch is a slide across keys.
    func keyDragged(_ spec: KeySpec, to point: CGPoint) -> Bool
    /// The finger lifted. True when it was a slide, which the host has dealt with.
    func keyDragEnded(_ spec: KeySpec) -> Bool
    func trace(_ what: String)
}

final class KeyView: UIView {
    let spec: KeySpec
    weak var host: KeyHost?

    private let label = UILabel()
    private let icon = UIImageView()
    /// Blue return key, as stock draws it when the field has an action (go, search, send...).
    var accent = false { didSet { setPressed(false) } }
    /// Return key while the field is empty and the app wants it disabled: lighter key, faint icon.
    var dimmed = false { didSet { setPressed(false) } }
    private var start = CGPoint.zero
    private var dir: Dir?
    private var showAll = false      // long press reveals every flick option
    private var holdTimer: Timer?
    private var petals: [UIView] = []

    private let isSelected: Bool

    init(spec: KeySpec, isSelected: Bool = false) {
        self.spec = spec
        self.isSelected = isSelected
        super.init(frame: .zero)
        isMultipleTouchEnabled = true   // a second finger on the same key is a second press, see touchesBegan
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous

        label.text = spec.label
        label.numberOfLines = 2
        label.textAlignment = .center
        label.textColor = .label
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.font = spec.isFunction ? .systemFont(ofSize: 17) : .systemFont(ofSize: spec.label.count > 3 ? 18 : 22, weight: .medium)
        if let sub = spec.sub {
            let text = NSMutableAttributedString(string: spec.label + "\n", attributes: [.font: UIFont.systemFont(ofSize: 22)])
            text.append(NSAttributedString(string: sub, attributes: [.font: UIFont.systemFont(ofSize: 11), .kern: 1]))
            label.attributedText = text
        } else if spec.label.first?.isASCII == true, !spec.isFunction, spec.w == 0 || spec.label.count > 1 {
            // Latin and symbol keys are lighter and spaced out, as in the stock layout.
            label.attributedText = Self.latinLabel(spec.label)
        }
        icon.contentMode = .center
        icon.tintColor = .label
        addSubview(label)
        addSubview(icon)
        setSymbol(spec.symbol)
        setPressed(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Small two-line caption, used when the face-mark key turns into the consonant cycle key.
    func setCaption(_ text: String?) {
        if let text {
            label.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 12)])
        } else {
            label.attributedText = Self.latinLabel(spec.label)
        }
    }

    /// Latin/symbol key label. "^_^" is drawn like the Japanese keyboard's face key:
    /// two carets side by side with a short bar tucked under the gap.
    private static func latinLabel(_ text: String) -> NSAttributedString {
        guard text == "^_^" else {
            return NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 18), .kern: 3])
        }
        let caret: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 22, weight: .medium), .kern: -6.5]
        let face = NSMutableAttributedString(string: "^", attributes: caret)
        face.append(NSAttributedString(string: "_", attributes: [.font: UIFont.systemFont(ofSize: 20, weight: .bold), .kern: -6.5, .baselineOffset: 3]))
        face.append(NSAttributedString(string: "^", attributes: [.font: UIFont.systemFont(ofSize: 22, weight: .medium)]))
        return face
    }

    /// 두벌식 shift: the same key, showing what it types now.
    func setLabel(_ text: String) { label.text = text }

    /// How far touches count beyond the key's edge, so the gaps between narrow keys are not dead.
    var touchOutset = UIEdgeInsets.zero
    /// Moves the border with the key on each side: out for a key likelier than that neighbour, in for a less likely one.
    var lean: (left: CGFloat, right: CGFloat) = (0, 0)
    /// A likely key also takes the gap above and below it (it sits in front of its neighbours meanwhile).
    var leanY: (top: CGFloat, bottom: CGFloat) = (0, 0)

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.inset(by: UIEdgeInsets(top: -touchOutset.top - leanY.top, left: -touchOutset.left - lean.left,
                                      bottom: -touchOutset.bottom - leanY.bottom, right: -touchOutset.right - lean.right)).contains(point)
    }

    func setSymbol(_ name: String?) {
        icon.image = name.flatMap {
            UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 23, weight: .regular))
        }
        label.isHidden = icon.image != nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 3, dy: 0)
        icon.frame = bounds
    }

    private func setPressed(_ pressed: Bool) {
        backgroundColor = accent ? Palette.accent.withAlphaComponent(pressed ? 0.7 : 1)
            : dimmed ? Palette.disabled : pressed ? Palette.pressed : isSelected ? Palette.selected : (spec.isFunction ? Palette.function : Palette.letter)
        icon.tintColor = accent ? .white : dimmed ? UIColor.label.withAlphaComponent(0.25) : .label
    }

    // MARK: Touches

    private var tracking = false, trackX: CGFloat = 0, lastX: CGFloat = 0, trackY: CGFloat = 0, lastY: CGFloat = 0

    /// Blank the key face while the keyboard acts as a trackpad.
    func setBlank(_ blank: Bool) {
        label.alpha = blank ? 0 : 1
        icon.alpha = blank ? 0 : 1
    }

    /// The key under the finger that came down last. Fast typing overlaps: the next key goes down
    /// before this one is let go, sometimes even comes up first. As on the stock keyboard, a key is
    /// typed the moment another goes down, so nothing is lost or swapped.
    private static weak var current: KeyView?
    private var released = true
    /// The finger this press belongs to. A second one landing on the same key (two thumbs on space,
    /// a letter doubled) is a new press, not something to ignore.
    private weak var touch: UITouch?
    private var began: CFTimeInterval = 0

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        Self.current?.release()
        Self.current = self
        released = false
        touch = t
        began = CACurrentMediaTime()
        host?.trace("↓" + spec.label)
        start = t.location(in: self)
        lastX = start.x
        lastY = start.y
        dir = nil
        showAll = false
        setPressed(true)
        host?.keyDown(spec)
        if case .space = spec.kind {
            // Holding space turns the keyboard into a trackpad, as on the stock keyboard.
            holdTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
                guard let self else { return }
                self.tracking = true
                self.trackX = self.lastX
                self.trackY = self.lastY
                self.host?.cursorMode(true)
            }
        } else if !spec.flicks.isEmpty {
            holdTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
                self?.showAll = true
                self?.updatePetals()
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !released, let t = touch, touches.contains(t) else { return }
        let p = t.location(in: self)
        lastX = p.x
        lastY = p.y
        if tracking {
            let rows = Int((p.y - trackY) / 24)   // one line per 24pt of vertical travel
            if rows != 0 {
                trackY += CGFloat(rows) * 24
                host?.moveCursor(lines: rows)
            }
            let steps = Int((p.x - trackX) / 9)   // one character per 9pt of travel
            if steps != 0 {
                trackX += CGFloat(steps) * 9
                host?.moveCursor(by: steps)
            }
            return
        }
        if let parent = superview, host?.keyDragged(spec, to: t.location(in: parent)) == true {
            // A slide across the keys is neither a flick nor a hold.
            holdTimer?.invalidate()
            if dir != nil || showAll { dir = nil; showAll = false; updatePetals() }
            return
        }
        let dx = p.x - start.x, dy = p.y - start.y
        var new: Dir?
        if max(abs(dx), abs(dy)) > 22 {   // a flick has to be meant: 14 fired on a finger that only rolled
            new = abs(dx) > abs(dy) ? (dx > 0 ? .east : .west) : (dy > 0 ? .south : .north)
            if spec.flicks[new!] == nil { new = nil }
        }
        // A flick that starts before the hold fires stays a quick flick (single bubble).
        if new != nil, !showAll { holdTimer?.invalidate() }
        // A flick under way is not a hold: the key's long-press action must not fire mid-flick.
        if new != nil, dir == nil { host?.keyCancelled(spec) }
        if new != dir { dir = new; updatePetals() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch, touches.contains(touch) { release() }
    }

    private func release() {
        guard !released else { return }
        released = true
        host?.trace("↑" + spec.label)
        let flick = dir, wasTracking = tracking
        finish()
        if host?.keyDragEnded(spec) == true { return }
        if wasTracking { host?.keyCancelled(spec) } else { host?.keyUp(spec, flick: flick) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !released, let touch, touches.contains(touch) else { return }
        // A system gesture took the touch away. From a quick tap that is still a key press.
        host?.trace("✕" + spec.label)
        if !tracking, CACurrentMediaTime() - began < 0.3 { return release() }
        released = true
        finish()
        host?.keyCancelled(spec)
    }

    /// A long press can swap the whole layout under the finger: take the petals along.
    override func willMove(toSuperview newSuperview: UIView?) {
        super.willMove(toSuperview: newSuperview)
        guard newSuperview == nil else { return }
        holdTimer?.invalidate()
        petals.forEach { $0.removeFromSuperview() }
        petals = []
    }

    private func finish() {
        holdTimer?.invalidate()
        holdTimer = nil
        if tracking { tracking = false; host?.cursorMode(false) }
        dir = nil
        showAll = false
        updatePetals()
        setPressed(false)
    }

    // MARK: Flick petals

    /// Gaps between keys, set by the keyboard when it lays out; petals sit on the neighbouring keys.
    static var gap = CGSize(width: 6, height: 7)

    private var centerText: String {
        if case let .text(taps, _) = spec.kind, let first = taps.first { return first }
        return spec.label
    }

    private func petalLabel(_ text: String, center: CGPoint, in host: UIView) {
        let l = UILabel()
        // A flick that is an action, not a character, is named by its symbol.
        if let icon = UIImage(systemName: text, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22)) {
            l.attributedText = NSAttributedString(attachment: NSTextAttachment(image: icon.withTintColor(.label)))
        } else { l.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: text.count > 1 ? 20 : 27), .foregroundColor: UIColor.label, .languageIdentifier: "ko"]) }
        l.sizeToFit()
        l.center = center
        host.addSubview(l)
    }

    /// Drawn like the stock flick keyboard: a quick flick shows one bubble on the neighbouring key with a
    /// tail pointing back at this key; holding shows a cross of every direction with the chosen arm lit.
    private func updatePetals() {
        petals.forEach { $0.removeFromSuperview() }
        petals = []
        guard let parent = superview, showAll || dir != nil else { return }
        let host = UIView(frame: parent.bounds)
        host.isUserInteractionEnabled = false
        parent.addSubview(host)
        petals = [host]
        let shape = CAShapeLayer()
        shape.fillColor = Palette.petal.resolvedColor(with: traitCollection).cgColor
        host.layer.addSublayer(shape)

        // Nothing can be drawn outside the keyboard view, so arms are clamped to it (the top row's north arm gets shorter).
        func arm(_ d: Dir) -> CGRect { rawArm(d).intersection(parent.bounds) }
        func rawArm(_ d: Dir) -> CGRect {
            switch d {
            case .east: return frame.offsetBy(dx: frame.width + Self.gap.width, dy: 0)
            case .west: return frame.offsetBy(dx: -frame.width - Self.gap.width, dy: 0)
            case .south: return frame.offsetBy(dx: 0, dy: frame.height + Self.gap.height)
            case .north: return frame.offsetBy(dx: 0, dy: -frame.height - Self.gap.height)
            }
        }

        if showAll {
            var column = frame, row = frame
            for d in spec.flicks.keys {
                if d == .north || d == .south { column = column.union(arm(d)) } else { row = row.union(arm(d)) }
            }
            let path = UIBezierPath(roundedRect: column, cornerRadius: 10)
            path.append(UIBezierPath(roundedRect: row, cornerRadius: 10))
            shape.path = path.cgPath
            if let dir {
                let lit = CALayer()
                lit.frame = arm(dir)
                lit.cornerRadius = 10
                lit.backgroundColor = Palette.petalLit.resolvedColor(with: traitCollection).cgColor
                host.layer.addSublayer(lit)
            }
            petalLabel(centerText, center: CGPoint(x: frame.midX, y: frame.midY), in: host)
            for (d, text) in spec.flicks { petalLabel(text, center: CGPoint(x: arm(d).midX, y: arm(d).midY), in: host) }
            return
        }

        guard let dir, let text = spec.flicks[dir] else { return }
        // Unit vector towards the bubble (u) and across it (v).
        let u: CGVector, alongU: CGFloat, gapU: CGFloat
        switch dir {
        case .east: u = CGVector(dx: 1, dy: 0); alongU = frame.width; gapU = Self.gap.width
        case .west: u = CGVector(dx: -1, dy: 0); alongU = frame.width; gapU = Self.gap.width
        case .south: u = CGVector(dx: 0, dy: 1); alongU = frame.height; gapU = Self.gap.height
        case .north: u = CGVector(dx: 0, dy: -1); alongU = frame.height; gapU = Self.gap.height
        }
        let v = CGVector(dx: -u.dy, dy: u.dx)
        let half = (u.dx != 0 ? frame.height : frame.width) / 2
        // Room between this key's centre and the edge of the keyboard view in the flick direction.
        let room = u.dx > 0 ? parent.bounds.maxX - frame.midX : u.dx < 0 ? frame.midX : u.dy > 0 ? parent.bounds.maxY - frame.midY : frame.midY
        let near = alongU / 2 + gapU, far = min(near + alongU + 4, room), tip = alongU / 2 - 8, r: CGFloat = 10
        // No room that way (a key at the keyboard's edge): the bubble sits on the key itself.
        guard far - near > 24 else {
            shape.path = UIBezierPath(roundedRect: frame, cornerRadius: r).cgPath
            petalLabel(text, center: CGPoint(x: frame.midX, y: frame.midY), in: host)
            return
        }
        func pt(_ a: CGFloat, _ b: CGFloat) -> CGPoint {
            CGPoint(x: frame.midX + u.dx * a + v.dx * b, y: frame.midY + u.dy * a + v.dy * b)
        }
        let path = UIBezierPath()
        path.move(to: pt(near, -half))
        path.addLine(to: pt(far - r, -half))
        path.addQuadCurve(to: pt(far, -half + r), controlPoint: pt(far, -half))
        path.addLine(to: pt(far, half - r))
        path.addQuadCurve(to: pt(far - r, half), controlPoint: pt(far, half))
        path.addLine(to: pt(near, half))
        path.addLine(to: pt(tip, 0))
        path.close()
        shape.path = path.cgPath
        petalLabel(text, center: pt((near + far) / 2, 0), in: host)
    }
}
