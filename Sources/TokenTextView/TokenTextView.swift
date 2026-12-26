import UIKit
import TextEditor

/// A TextKit 2 text view that applies registered token detectors and their optional effects.
open class TokenTextView: TextEditorTextView {
    var behaviors: [any TokenBehavior] = []
    var isReplacingMatches = false
    var pendingEditRange: NSRange?
    var hasTrackedChangeSinceLastNotification = false
    var requiresFullScanAfterMarkedText = false
    var didPerformInitialTextScan = false
    var originalTypingForegroundColor: UIColor?
    var pasteboard = UIPasteboard.general

    /// Receives text and editing-state notifications. The host owns and retains the delegate.
    public weak var tokenDelegate: (any TokenTextViewDelegate)?

    /// The text content with TokenTextView-managed attachments restored to their original literals.
    /// This value is generated on demand and is suitable for saving or sending edited content.
    public var plainText: String {
        let range = NSRange(location: 0, length: textStorage.length)
        return textStorage.plainTextReplacingMarkedAttachments(in: range) ?? textStorage.string
    }

    /// Creates a TextKit 2 text view. Register behaviors before adding it to a window when possible.
    public override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        precondition(textLayoutManager != nil, "TokenTextView requires TextKit 2.")
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        precondition(textLayoutManager != nil, "TokenTextView requires TextKit 2.")
    }

    /// Separates an inserted trailing registered token from subsequent typing.
    public override func textForInsertion(_ text: String, in insertionRange: UITextRange) -> String {
        guard !text.isEmpty, text.last?.isWhitespace != true else { return text }
        let range = NSRange(location: 0, length: text.utf16.count)
        let matches = text.registeredMatches(in: range, behaviors: behaviors)
        guard matches.last.map({ NSMaxRange($0.match.range) == range.length }) == true else {
            return text
        }
        return textWithTrailingSpaceIfNeeded(
            text,
            replacingThrough: offset(from: beginningOfDocument, to: insertionRange.end)
        )
    }

    private func textWithTrailingSpaceIfNeeded(_ text: String, replacingThrough endLocation: Int) -> String {
        guard text.last?.isWhitespace != true else { return text }
        let followingText = (textStorage.string as NSString).substring(from: endLocation)
        if let followingCharacter = followingText.first,
           !followingCharacter.isLetter && !followingCharacter.isNumber {
            return text
        }
        return text + " "
    }

    /// Registers or replaces a behavior with the same detector identifier.
    public func register(_ behavior: any TokenBehavior) {
        precondition(behavior.detector.maximumTokenLength > 0, "maximumTokenLength must be positive.")
        if let index = behaviors.firstIndex(where: { $0.detector.identifier == behavior.detector.identifier }) {
            behaviors[index] = behavior
        } else {
            behaviors.append(behavior)
        }

        guard didPerformInitialTextScan else { return }
        replaceMatches()
        applyBehaviorAttributes(in: nil)
        tokenDelegate?.tokenTextView(self, didChangeTextIn: nil)
    }

    /// Removes a registered behavior by detector identifier. Its attachments are restored to text.
    public func unregisterBehavior(identifier: TokenBehaviorIdentifier) {
        behaviors.removeAll { $0.detector.identifier == identifier }
        guard didPerformInitialTextScan else { return }
        replaceMatches()
        applyBehaviorAttributes(in: nil)
        tokenDelegate?.tokenTextView(self, didChangeTextIn: nil)
    }

    /// Re-runs registered token detectors against the current text.
    /// Existing managed attachments are restored to their literals before being checked again,
    /// so unavailable attachments are removed and changed attachments can be refreshed.
    public func refreshTokens() {
        restoreMarkedAttachmentsToLiterals()
        replaceMatches()
        applyBehaviorAttributes(in: nil)
        tokenDelegate?.tokenTextView(self, didChangeTextIn: nil)
    }

    /// The active token context at the caret, for the app to use when searching suggestions.
    public var activeSuggestionContext: TokenSuggestionContext? {
        guard selectedRange.length == 0, markedTextRange == nil else { return nil }
        let text = textStorage.string
        let nsText = text as NSString
        for behavior in behaviors.sorted(by: { $0.detector.priority > $1.detector.priority }) {
            guard let contextSearch = behavior.detector.suggestionContextSearch,
                  let match = contextSearch(nsText, selectedRange) else { continue }
            return TokenSuggestionContext(
                behaviorIdentifier: behavior.detector.identifier,
                text: text,
                selectedRange: selectedRange,
                tokenRange: match.tokenRange,
                prefix: match.prefix,
                suffix: match.suffix
            )
        }
        return nil
    }

    /// Replaces the token in a suggestion context with the selected suggestion text.
    ///
    /// The context must still match the current suggestion context. Stale contexts are ignored.
    /// The replacement is sent through the text view's delegate and normal editing pipeline.
    public func applySuggestion(_ replacementText: String, for context: TokenSuggestionContext) {
        guard activeSuggestionContext == context,
              let tokenRange = Range(context.tokenRange, in: context.text) else {
            return
        }

        let appliedText = textWithTrailingSpaceIfNeeded(
            replacementText,
            replacingThrough: NSMaxRange(context.tokenRange)
        )

        let originalColor = originalForegroundColor(atUTF16Location: context.tokenRange.location)
            ?? originalTypingForegroundColor ?? textColor ?? .label
        originalTypingForegroundColor = originalColor
        setTypingForegroundColor(originalColor)

        virtualKeyboard.replaceText(tokenRange, withText: appliedText)

        let replacementRange = NSRange(
            location: context.tokenRange.location,
            length: appliedText.utf16.count
        )
        guard NSMaxRange(replacementRange) <= textStorage.length,
              textStorage.attributedSubstring(from: replacementRange).string == appliedText else {
            return
        }

        let replacementEnd = NSMaxRange(replacementRange)
        if appliedText.last?.isWhitespace != true,
           selectedRange == NSRange(location: replacementEnd, length: 0),
           replacementEnd < textStorage.length,
           (textStorage.string as NSString).substring(with: NSRange(location: replacementEnd, length: 1)) == " " {
            selectedRange = NSRange(location: replacementEnd + 1, length: 0)
        }

        textStorage.removeAttribute(.markedTextOriginalForegroundColor, range: replacementRange)
        textStorage.addAttribute(.foregroundColor, value: originalColor, range: replacementRange)
        applyBehaviorAttributes(in: replacementRange)
        updateTypingAttributesForegroundColor()
    }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, !didPerformInitialTextScan else { return }
        didPerformInitialTextScan = true
        replaceMatches()
        applyBehaviorAttributes(in: nil)
        tokenDelegate?.tokenTextView(self, didChangeTextIn: nil)
        notifyEditingStateChange()
    }

    public override func tintColorDidChange() {
        super.tintColorDidChange()
        applyBehaviorAttributes(in: nil)
        tokenDelegate?.tokenTextView(self, didChangeTextIn: nil)
    }

    public override func deleteBackward() {
        guard !expandMarkedAttachmentBeforeCaret() else { return }
        super.deleteBackward()
    }

    public override func insertText(_ text: String) {
        let replacementRange = markedTextRange ?? selectedTextRange
        let location = replacementRange.map { offset(from: beginningOfDocument, to: $0.start) }
        let originalColor = location.flatMap { originalForegroundColor(atUTF16Location: $0) }
            ?? originalTypingForegroundColor

        if let originalColor {
            setTypingForegroundColor(originalColor)
        }

        super.insertText(text)
    }

    public override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        let replacementRange = markedTextRange ?? selectedTextRange
        let location = replacementRange.map { offset(from: beginningOfDocument, to: $0.start) }
        let originalColor = location.flatMap { originalForegroundColor(atUTF16Location: $0) }

        super.setMarkedText(markedText, selectedRange: selectedRange)

        // UIKit can keep the token's foreground color while dropping custom
        // attributes during prediction replacement. Preserve the restoration
        // color so the normal commit scan can clear highlighting outside tokens.
        if let originalColor, let markedTextRange {
            let range = NSRange(
                location: offset(from: beginningOfDocument, to: markedTextRange.start),
                length: offset(from: markedTextRange.start, to: markedTextRange.end)
            )
            textStorage.addAttribute(.markedTextOriginalForegroundColor, value: originalColor, range: range)
        }
    }

    public override func performDefaultCut(_ sender: Any?) {
        guard let copiedText = markedTextAwareStringForSelection() else {
            super.performDefaultCut(sender)
            return
        }
        pasteboard.string = copiedText
        insertText("")
    }

    public override func performDefaultCopy(_ sender: Any?) {
        guard let copiedText = markedTextAwareStringForSelection() else {
            super.performDefaultCopy(sender)
            return
        }
        pasteboard.string = copiedText
    }

    public override func performDefaultPaste(_ sender: Any?) {
        guard let pastedText = pasteboard.string else {
            super.performDefaultPaste(sender)
            return
        }
        insertText(pastedText)
    }
}
