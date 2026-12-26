import SwiftUI
import UIKit
import XCTest
@testable import ShoalBot

@MainActor
final class ComposerTextViewTests: XCTestCase {
    func testTextViewDidChangeUpdatesBindingAndPlaceholderVisibility() {
        var currentText = ""
        var focused = false
        let view = ComposerTextView(
            text: Binding(get: { currentText }, set: { currentText = $0 }),
            isFocused: Binding(get: { focused }, set: { focused = $0 }),
            placeholder: "Message Shoal Bot",
            placeholderColor: .gray,
            isDisabled: false,
            canSend: true,
            onSubmit: {}
        )

        let tv = ShoalComposerUITextView()
        let coordinator = view.makeCoordinator()
        tv.delegate = coordinator
        tv.updatePlaceholderVisibility()
        XCTAssertFalse(tv.placeholderLabel.isHidden)

        tv.text = "Hello"
        coordinator.textViewDidChange(tv)

        XCTAssertEqual(currentText, "Hello")
        XCTAssertTrue(tv.placeholderLabel.isHidden)
    }

    func testReturnKeySubmitsWhenCanSendAndShiftNotHeld() {
        var submitCount = 0
        var text = "Hi"
        var focused = true
        let view = ComposerTextView(
            text: Binding(get: { text }, set: { text = $0 }),
            isFocused: Binding(get: { focused }, set: { focused = $0 }),
            placeholder: "Message Shoal Bot",
            placeholderColor: .gray,
            isDisabled: false,
            canSend: true,
            onSubmit: { submitCount += 1 }
        )

        let tv = ShoalComposerUITextView()
        let coordinator = view.makeCoordinator()

        let shouldInsert = coordinator.textView(tv, shouldChangeTextIn: NSRange(location: 2, length: 0), replacementText: "\n")
        XCTAssertFalse(shouldInsert)
        XCTAssertEqual(submitCount, 1)

        // Shift+Return inserts newline instead of submitting
        tv.isShiftHeld = true
        let shouldInsertWithShift = coordinator.textView(tv, shouldChangeTextIn: NSRange(location: 2, length: 0), replacementText: "\n")
        XCTAssertTrue(shouldInsertWithShift)
        XCTAssertEqual(submitCount, 1)

        // Normal characters always pass through
        tv.isShiftHeld = false
        XCTAssertTrue(coordinator.textView(tv, shouldChangeTextIn: NSRange(location: 2, length: 0), replacementText: "a"))
    }
}
