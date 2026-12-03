import SwiftUI
import UIKit

enum EditorSelectionMenuTokens {
	static let minimumButtonSize: CGFloat = 44
	static let minimumRowHeight: CGFloat = 48
	static let labelSpacing: CGFloat = 12
}

struct EditorSelectionMenuOption: Equatable {
	let id: AnyHashable
	let title: String
}

struct EditorSelectionMenu<Selection: Hashable>: UIViewRepresentable {
	let title: String
	@Binding var selection: Selection
	let options: [Selection]
	let label: (Selection) -> String
	let tint: Color
	@Environment(\.isEnabled) private var enabled

	func makeUIView(context: Context) -> EditorSelectionButton {
		EditorSelectionButton(type: .system)
	}

	func updateUIView(_ button: EditorSelectionButton, context: Context) {
		button.configure(title: title, options: options.map { EditorSelectionMenuOption(id: AnyHashable($0), title: label($0)) }, selection: AnyHashable(selection),
			tint: UIColor(tint), enabled: enabled) { value in
			if let option = options.first(where: { AnyHashable($0) == value }) { selection = option }
		}
	}

	func sizeThatFits(_ proposal: ProposedViewSize, uiView: EditorSelectionButton, context: Context) -> CGSize? {
		let width = max(EditorSelectionMenuTokens.minimumButtonSize, proposal.width ?? uiView.intrinsicContentSize.width)
		let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
		return CGSize(width: min(width, max(EditorSelectionMenuTokens.minimumButtonSize, size.width)), height: max(EditorSelectionMenuTokens.minimumButtonSize, size.height))
	}

	static func dismantleUIView(_ button: EditorSelectionButton, coordinator: ()) {
		button.cancelFocusReturn()
	}
}

final class EditorSelectionButton: UIButton {
	private var options: [EditorSelectionMenuOption] = []
	private var selection: AnyHashable?
	private var menuOptions: [EditorSelectionMenuOption] = []
	private var menuSelection: AnyHashable?
	private var choose: ((AnyHashable) -> Void)?
	private var menuOpen = false
	private var focusReturnID: UUID?

	override init(frame: CGRect) {
		super.init(frame: frame)
		showsMenuAsPrimaryAction = true
		changesSelectionAsPrimaryAction = true
		preferredMenuElementOrder = .fixed
		var style = UIButton.Configuration.plain()
		style.titleLineBreakMode = .byWordWrapping
		configuration = style
		titleLabel?.numberOfLines = 0
		titleLabel?.adjustsFontForContentSizeCategory = true
	}

	required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

	func configure(title: String, options: [EditorSelectionMenuOption], selection: AnyHashable, tint: UIColor, enabled: Bool, choose: @escaping (AnyHashable) -> Void) {
		self.options = options
		self.selection = selection
		self.choose = choose
		isEnabled = enabled
		tintColor = tint
		accessibilityLabel = title
		let selectedTitle = options.first { $0.id == selection }?.title ?? ""
		accessibilityValue = selectedTitle
		if configuration?.title != selectedTitle { configuration?.title = selectedTitle }
		refreshMenu()
	}

	private func refreshMenu() {
		// Keep UIKit's presented menu intact while selection and tint changes reach SwiftUI.
		guard !menuOpen, menuOptions != options || menuSelection != selection else { return }
		menuOptions = options
		menuSelection = selection
		menu = UIMenu(options: .singleSelection, children: options.map { value in
			UIAction(title: value.title, state: value.id == selection ? .on : .off) { [weak self] _ in
				guard let self else { return }
				self.selection = value.id
				self.menuSelection = value.id
				self.accessibilityValue = value.title
				self.choose?(value.id)
			}
		})
	}

	func cancelFocusReturn() {
		focusReturnID = nil
		choose = nil
	}

	override func didMoveToWindow() {
		super.didMoveToWindow()
		if window == nil { focusReturnID = nil }
	}

	override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
		menuOpen = true
		focusReturnID = UIAccessibility.isVoiceOverRunning ? UUID() : nil
		super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
	}

	override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
		super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
		let expectedID = focusReturnID
		let completion = { [weak self] in
			guard let self else { return }
			self.menuOpen = false
			self.refreshMenu()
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
			self.accessibilityValue = self.options.first { $0.id == self.selection }?.title
			UIAccessibility.post(notification: .layoutChanged, argument: self)
		}
		if let animator { animator.addCompletion(completion) } else { completion() }
	}
}

