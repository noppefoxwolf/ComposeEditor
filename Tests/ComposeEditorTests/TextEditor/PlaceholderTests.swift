import Testing
import UIKit
@testable import TextEditor

@MainActor
@Suite
struct PlaceholderTests {
    @Test
    func placeholderStaysAlignedWithCaretWhenBottomAttachmentIsTall() throws {
        let (window, _, view) = makeWindow(size: CGSize(width: 390, height: 400))
        defer { window.isHidden = true }

        view.textContainerInset = UIEdgeInsets(top: 16, left: 12, bottom: 20, right: 14)
        view.placeholder = "What's on your mind?"
        view.bottomAttachmentsView.addArrangedSubview(box(width: nil, height: 350))
        settle(window)
        settle(view)

        let label = try #require(findPlaceholderLabel(in: view, matching: "What's on your mind?"))
        let labelFrame = label.convert(label.bounds, to: view.textInputView)
        let caret = view.caretRect(for: view.beginningOfDocument)

        #expect(label.isDescendant(of: view.textInputView))
        #expect(abs(labelFrame.minY - view.textContainerInset.top) < 1.0)
        #expect(abs(labelFrame.minY - caret.minY) < 4.0)
        #expect(labelFrame.minY >= 0)
    }

    @Test(arguments: [false, true])
    func placeholderAlignsHorizontallyAndWrapsInsideTextContainer(rtl: Bool) throws {
        let (window, controller, view) = makeWindow(size: CGSize(width: 320, height: 480))
        defer { window.isHidden = true }

        view.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
        view.contentInsetAdjustmentBehavior = .scrollableAxes
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 16)
        view.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 16, right: 14)
        view.leadingAttachmentsView.addArrangedSubview(box(width: 44, height: 44))
        view.placeholder = "A long placeholder string that should wrap cleanly inside the text container without clipping."
        settle(window)
        settle(view)

        let label = try #require(findPlaceholderLabel(in: view, matching: view.placeholder!))
        let labelFrame = label.convert(label.bounds, to: view.textInputView)
        let padding = view.textContainer.lineFragmentPadding
        let expectedLeft = view.textContainerInset.left + padding
        let expectedRight = view.textInputView.bounds.width - view.textContainerInset.right - padding

        #expect(label.numberOfLines == 0)
        #expect(abs(labelFrame.minX - expectedLeft) < 1.0)
        #expect(abs(labelFrame.maxX - expectedRight) < 1.0)
        #expect(labelFrame.width > 0)
        #expect(labelFrame.height > (view.font?.lineHeight ?? 0) * 1.5)
    }

    @Test
    func placeholderUsesPlaceholderTextColorAndMatchesFont() throws {
        let view = AttachmentTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        view.placeholder = "Compose"
        settle(view)

        let label = try #require(findPlaceholderLabel(in: view, matching: "Compose"))
        #expect(label.textColor == .placeholderText)
        #expect(label.font == view.font)
        #expect(!label.isAccessibilityElement)

        let customFont = UIFont.systemFont(ofSize: 22, weight: .semibold)
        view.font = customFont
        #expect(label.font == customFont)

        view.textAlignment = .center
        #expect(label.textAlignment == .center)

        view.adjustsFontForContentSizeCategory = true
        #expect(label.adjustsFontForContentSizeCategory)
    }

    @Test
    func placeholderTracksHeaderTopAttachmentsAndLineFragmentPadding() throws {
        let (window, _, view) = makeWindow(size: CGSize(width: 320, height: 480))
        defer { window.isHidden = true }

        view.textContainerInset = UIEdgeInsets(top: 10, left: 12, bottom: 16, right: 14)
        view.placeholder = "Compose"
        view.headerAttachmentsView.addArrangedSubview(box(width: nil, height: 30))
        view.topAttachmentsView.addArrangedSubview(box(width: nil, height: 40))
        settle(window)
        settle(view)

        let label = try #require(findPlaceholderLabel(in: view, matching: "Compose"))
        let frameBefore = label.convert(label.bounds, to: view.textInputView)
        let caret = view.caretRect(for: view.beginningOfDocument)

        #expect(abs(frameBefore.minY - 80) < 1.0)
        #expect(abs(frameBefore.minY - caret.minY) < 4.0)

        view.textContainer.lineFragmentPadding = 12
        settle(view)
        let frameAfter = label.convert(label.bounds, to: view.textInputView)
        #expect(abs(frameAfter.minX - (view.textContainerInset.left + 12)) < 1.0)
        #expect(abs(frameAfter.maxX - (view.textInputView.bounds.width - view.textContainerInset.right - 12)) < 1.0)
    }

    @Test
    func placeholderVisibilityTracksInsertTextAndDeleteBackward() throws {
        let (window, _, view) = makeWindow(size: CGSize(width: 320, height: 300))
        defer { window.isHidden = true }

        view.placeholder = "Compose"
        settle(window)
        settle(view)

        let label = try #require(findPlaceholderLabel(in: view, matching: "Compose"))
        #expect(!label.isHidden)

        view.insertText("A")
        #expect(label.isHidden)

        view.deleteBackward()
        #expect(!label.isHidden)
    }

    @Test
    func placeholderVisibilityTracksTextAttributedTextAndMarkedText() throws {
        let (window, _, view) = makeWindow(size: CGSize(width: 320, height: 300))
        defer { window.isHidden = true }

        view.placeholder = "Compose"
        settle(window)
        settle(view)

        let label = try #require(findPlaceholderLabel(in: view, matching: "Compose"))
        #expect(!label.isHidden)

        // Setting attributedText hides placeholder
        view.attributedText = NSAttributedString(string: "Hello")
        #expect(label.isHidden)

        // Clearing attributedText shows placeholder again
        view.attributedText = NSAttributedString(string: "")
        #expect(!label.isHidden)

        // Setting plain text hides placeholder
        view.text = "World"
        #expect(label.isHidden)

        // Clearing plain text shows placeholder again
        view.text = ""
        #expect(!label.isHidden)

        // IME marked text hides placeholder even before committing
        view.setMarkedText("あ", selectedRange: NSRange(location: 1, length: 0))
        #expect(view.markedTextRange != nil)
        #expect(label.isHidden)

        view.unmarkText()
        view.text = ""
        #expect(!label.isHidden)
    }

    private func findPlaceholderLabel(in root: UIView, matching text: String) -> UILabel? {
        for subview in root.subviews {
            if let label = subview as? UILabel, label.text == text {
                return label
            }
            if let found = findPlaceholderLabel(in: subview, matching: text) {
                return found
            }
        }
        return nil
    }

    private func box(width: CGFloat?, height: CGFloat) -> UIView {
        let view = UIView()
        view.heightAnchor.constraint(equalToConstant: height).isActive = true
        if let width {
            view.widthAnchor.constraint(equalToConstant: width).isActive = true
        }
        return view
    }

    private func settle(_ view: UIView) {
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    private func makeWindow(size: CGSize) -> (UIWindow, UIViewController, AttachmentTextView) {
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = controller
        window.isHidden = false
        let view = AttachmentTextView()
        view.backgroundColor = .systemBackground
        view.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(view)
        NSLayoutConstraint.activate([
            view.leftAnchor.constraint(equalTo: controller.view.leftAnchor),
            view.rightAnchor.constraint(equalTo: controller.view.rightAnchor),
            view.topAnchor.constraint(equalTo: controller.view.topAnchor),
            view.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
        ])
        return (window, controller, view)
    }
}
