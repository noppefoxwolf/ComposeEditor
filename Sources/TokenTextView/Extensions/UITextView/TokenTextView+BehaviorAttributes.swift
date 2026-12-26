import UIKit

extension TokenTextView {
    func applyBehaviorAttributes(in changedRange: NSRange?) {
        assertUsesTextKit2()
        guard let textLayoutManager,
              let textContentManager = textLayoutManager.textContentManager else {
            return
        }

        let storage = textStorage
        guard storage.length > 0 else { return }

        let range: NSRange
        if let changedRange {
            range = changedRange.expandedForTokenSearch(
                maximumTokenLength: behaviors.map(\.detector.maximumTokenLength).max() ?? 0,
                textLength: storage.length
            )
        } else {
            range = NSRange(location: 0, length: storage.length)
        }
        guard range.length > 0,
              let scanTextRange = textRange(for: range, in: textContentManager) else {
            return
        }

        textLayoutManager.setRenderingAttributes([:], for: scanTextRange)

        let sourceText = storage.attributedSubstring(from: range).string
        let localRange = NSRange(location: 0, length: (sourceText as NSString).length)
        let matches = sourceText
            .registeredMatches(in: localRange, behaviors: behaviors)
            .map { $0.offset(by: range.location) }
        for registeredMatch in matches {
            guard let attributes = registeredMatch.behavior.attributes else { continue }
            let attributesProvider = attributes.provider
            let match = registeredMatch.match
            guard let matchAttributes = attributesProvider(
                match,
                tintColor,
                storage.attributes(at: match.range.location, effectiveRange: nil)
            ),
            let matchTextRange = textRange(for: match.range, in: textContentManager) else {
                continue
            }
            textLayoutManager.setRenderingAttributes(matchAttributes, for: matchTextRange)
        }
    }

    private func textRange(
        for nsRange: NSRange,
        in textContentManager: NSTextContentManager
    ) -> NSTextRange? {
        let documentStart = textContentManager.documentRange.location
        guard let start = textContentManager.location(documentStart, offsetBy: nsRange.location),
              let end = textContentManager.location(start, offsetBy: nsRange.length) else {
            return nil
        }
        return NSTextRange(location: start, end: end)
    }
}
