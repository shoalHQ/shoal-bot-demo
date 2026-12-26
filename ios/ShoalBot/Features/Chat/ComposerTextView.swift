import SwiftUI
import UIKit

/// Native UITextView backing the chat composer so hardware & software keyboard typing,
/// selection, paste, and multiline auto-sizing work reliably without SwiftUI VerticalTextView
/// responder conflicts.
final class ShoalComposerUITextView: UITextView {
    let placeholderLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        label.textColor = UIColor(AppTheme.textMuted)
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.isUserInteractionEnabled = false
        return label
    }()

    var isShiftHeld: Bool = false

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        addSubview(placeholderLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let x = textContainerInset.left + textContainer.lineFragmentPadding
        let width = max(0, bounds.width - x - textContainerInset.right - textContainer.lineFragmentPadding)
        let lineHeight = placeholderLabel.font.lineHeight
        let y = textContainerInset.top
        placeholderLabel.frame = CGRect(x: x, y: y, width: width, height: lineHeight)
    }

    func updatePlaceholderVisibility() {
        placeholderLabel.isHidden = !(text ?? "").isEmpty
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if let key = press.key, key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
                isShiftHeld = true
            }
        }
        super.pressesBegan(presses, with: event)
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        for press in presses {
            if let key = press.key, key.keyCode == .keyboardLeftShift || key.keyCode == .keyboardRightShift {
                isShiftHeld = false
            }
        }
        super.pressesEnded(presses, with: event)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        isShiftHeld = false
        super.pressesCancelled(presses, with: event)
    }
}

struct ComposerTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    var placeholder: String
    var placeholderColor: Color
    var isDisabled: Bool
    var canSend: Bool
    var onSubmit: () -> Void

    private static let minHeight: CGFloat = 36
    private static let maxHeight: CGFloat = 116

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ShoalComposerUITextView {
        let tv = ShoalComposerUITextView()
        tv.backgroundColor = .clear
        tv.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        tv.textColor = .white
        tv.tintColor = .white
        tv.keyboardAppearance = .dark
        tv.returnKeyType = .send
        tv.autocapitalizationType = .sentences
        tv.autocorrectionType = .default
        tv.isScrollEnabled = false
        tv.alwaysBounceVertical = false
        tv.showsHorizontalScrollIndicator = false
        tv.showsVerticalScrollIndicator = true
        tv.indicatorStyle = .white
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        tv.textContainer.lineFragmentPadding = 0
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tv.accessibilityLabel = placeholder
        tv.delegate = context.coordinator

        tv.text = text
        tv.placeholderLabel.text = placeholder
        tv.placeholderLabel.textColor = UIColor(placeholderColor)
        tv.updatePlaceholderVisibility()
        return tv
    }

    func updateUIView(_ uiView: ShoalComposerUITextView, context: Context) {
        context.coordinator.parent = self
        uiView.isEditable = !isDisabled
        uiView.isUserInteractionEnabled = !isDisabled

        if uiView.placeholderLabel.text != placeholder {
            uiView.placeholderLabel.text = placeholder
            uiView.accessibilityLabel = placeholder
        }
        uiView.placeholderLabel.textColor = UIColor(placeholderColor)

        // Never overwrite active typing or marked IME text
        if uiView.markedTextRange == nil && uiView.text != text {
            uiView.text = text
            uiView.invalidateIntrinsicContentSize()
        }
        uiView.updatePlaceholderVisibility()

        // Sync first responder cleanly without fighting UIKit transitions
        if isFocused && !uiView.isFirstResponder && !isDisabled && uiView.window != nil {
            DispatchQueue.main.async {
                guard !uiView.isFirstResponder, self.isFocused, !self.isDisabled else { return }
                uiView.becomeFirstResponder()
            }
        } else if !isFocused && uiView.isFirstResponder {
            DispatchQueue.main.async {
                guard uiView.isFirstResponder, !self.isFocused else { return }
                uiView.resignFirstResponder()
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ShoalComposerUITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? uiView.bounds.width
        guard width > 0 else {
            return CGSize(width: 100, height: Self.minHeight)
        }
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let shouldScroll = fitting.height > Self.maxHeight
        if uiView.isScrollEnabled != shouldScroll {
            uiView.isScrollEnabled = shouldScroll
        }
        let clampedHeight = min(max(fitting.height, Self.minHeight), Self.maxHeight)
        return CGSize(width: width, height: clampedHeight)
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ComposerTextView

        init(parent: ComposerTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            if let composer = textView as? ShoalComposerUITextView {
                composer.updatePlaceholderVisibility()
            }
            let updated = textView.text ?? ""
            if parent.text != updated {
                parent.text = updated
            }
            textView.invalidateIntrinsicContentSize()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused {
                DispatchQueue.main.async {
                    self.parent.isFocused = true
                }
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.isFocused {
                DispatchQueue.main.async {
                    self.parent.isFocused = false
                }
            }
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String
        ) -> Bool {
            if text == "\n" {
                let shiftHeld = (textView as? ShoalComposerUITextView)?.isShiftHeld ?? false
                if !shiftHeld && parent.canSend {
                    parent.onSubmit()
                    return false
                }
                return true
            }
            return true
        }
    }
}
