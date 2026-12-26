import Combine
import UIKit

open class PlaceholderTextView: UITextView {

    let placeholderLabel: UILabel = {
        let label = UILabel()
        label.textColor = .placeholderText
        label.numberOfLines = 0
        label.isUserInteractionEnabled = false
        label.isAccessibilityElement = false
        return label
    }()

    public var placeholder: String? = nil {
        didSet {
            placeholderLabel.text = placeholder
            applyContentAvailable()
        }
    }

    open override var text: String! {
        didSet {
            applyContentAvailable()
        }
    }

    open override var attributedText: NSAttributedString! {
        didSet {
            applyContentAvailable()
        }
    }

    open override var font: UIFont? {
        didSet { applyFont() }
    }

    open override var textAlignment: NSTextAlignment {
        didSet { placeholderLabel.textAlignment = textAlignment }
    }

    open override var adjustsFontForContentSizeCategory: Bool {
        didSet { placeholderLabel.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory }
    }

    open override var textContainerInset: UIEdgeInsets {
        didSet { applyInsets() }
    }

    private var topConstraint: NSLayoutConstraint? = nil
    private var leftConstraint: NSLayoutConstraint? = nil
    private var rightConstraint: NSLayoutConstraint? = nil

    private var cancellables: Set<AnyCancellable> = []

    public override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        commonInit()
    }

    required public init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)
        commonInit()
    }

    private func commonInit() {
        if font == nil {
            font = .preferredFont(forTextStyle: .body)
        }
        applyFont()
        placeholderLabel.textAlignment = textAlignment
        placeholderLabel.adjustsFontForContentSizeCategory = adjustsFontForContentSizeCategory

        textInputView.addSubview(placeholderLabel)
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false

        let top = placeholderLabel.topAnchor.constraint(
            equalTo: textInputView.topAnchor
        )
        let left = placeholderLabel.leftAnchor.constraint(
            equalTo: textInputView.leftAnchor
        )
        let right = placeholderLabel.rightAnchor.constraint(
            equalTo: textInputView.rightAnchor
        )
        right.priority = .init(999)
        topConstraint = top
        leftConstraint = left
        rightConstraint = right
        NSLayoutConstraint.activate([top, left, right])

        NotificationCenter.default
            .publisher(
                for: UITextView.textDidChangeNotification,
                object: self
            )
            .sink { [weak self] _ in
                self?.applyContentAvailable()
            }
            .store(in: &cancellables)

        applyInsets()
        applyContentAvailable()
    }

    open override func layoutSubviews() {
        let direction: UISemanticContentAttribute = effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? .forceRightToLeft : .forceLeftToRight
        if placeholderLabel.semanticContentAttribute != direction {
            placeholderLabel.semanticContentAttribute = direction
        }
        applyInsets(requestLayout: false)
        super.layoutSubviews()
    }

    open override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        super.setMarkedText(markedText, selectedRange: selectedRange)
        applyContentAvailable()
    }

    open override func unmarkText() {
        super.unmarkText()
        applyContentAvailable()
    }

    open func isContentAvailable() -> Bool {
        !(text ?? "").isEmpty || (attributedText?.length ?? 0) > 0 || markedTextRange != nil
    }

    public func applyContentAvailable() {
        let isHidden = isContentAvailable()
        if placeholderLabel.isHidden != isHidden {
            placeholderLabel.isHidden = isHidden
        }
    }

    // https://github.com/Hoangtaiki/PlaceholderUITextView#some-notes
    private func applyInsets(requestLayout: Bool = true) {
        let padding = textContainer.lineFragmentPadding
        let top = textContainerInset.top
        let left = textContainerInset.left + padding
        let right = -(textContainerInset.right + padding)

        var changed = false
        if topConstraint?.constant != top {
            topConstraint?.constant = top
            changed = true
        }
        if leftConstraint?.constant != left {
            leftConstraint?.constant = left
            changed = true
        }
        if rightConstraint?.constant != right {
            rightConstraint?.constant = right
            changed = true
        }
        if changed && requestLayout {
            setNeedsLayout()
        }
    }

    func applyFont() {
        placeholderLabel.font = font
    }
}
