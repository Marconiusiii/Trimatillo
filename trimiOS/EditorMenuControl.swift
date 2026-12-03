import UIKit

// UIKit owns menu presentation. Both selection and command buttons use the
// same dismissal completion, so focus is returned before a command opens a screen.
class EditorMenuControl: UIButton {
	private(set) var menuIsOpen = false
	private var focusReturnID: UUID?

	func cancelFocusReturn() { focusReturnID = nil }
	func menuWillOpen() {}
	func menuDidClose() {}

	override func didMoveToWindow() {
		super.didMoveToWindow()
		if window == nil { focusReturnID = nil }
	}

	override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
		menuIsOpen = true
		focusReturnID = UIAccessibility.isVoiceOverRunning ? UUID() : nil
		menuWillOpen()
		super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
	}

	override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
		super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
		let expectedID = focusReturnID
		let completion = { [weak self] in
			guard let self else { return }
			self.menuIsOpen = false
			defer { self.menuDidClose() }
			guard let expectedID, self.focusReturnID == expectedID else { return }
			self.focusReturnID = nil
			guard UIAccessibility.isVoiceOverRunning, self.isEnabled,
				let window = self.window, window.isKeyWindow,
				window.windowScene?.activationState == .foregroundActive else { return }
			var ancestor: UIView? = self
			while let view = ancestor {
				guard !view.isHidden, view.alpha > 0 else { return }
				ancestor = view.superview
			}
			var responder: UIResponder? = self
			while let current = responder {
				if let controller = current as? UIViewController,
					controller.isBeingDismissed || controller.presentedViewController != nil { return }
				responder = current.next
			}
			UIAccessibility.post(notification: .layoutChanged, argument: self)
		}
		if let animator { animator.addCompletion(completion) } else { completion() }
	}
}
