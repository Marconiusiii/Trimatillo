import SwiftUI
import UIKit

// Use for app-owned command menus. Use EditorSelectionPicker for stored values.
// A primaryAction keeps tap-to-open behavior and reserves the menu for long press.
// Native custom actions expose the same enabled commands to assistive technology.
struct EditorMenuButton: UIViewRepresentable {
	let title: String
	let actions: [EditorMenuAction]
	var subtitle: String? = nil
	var symbol: String? = nil
	var prominent = true
	var filled = false
	var primaryAction: (() -> Void)? = nil
	@Environment(\.isEnabled) private var enabled
	@AppStorage("controlColor", store: EditorPreferences.shared) private var color = ControlColor.teal

	func makeUIView(context: Context) -> MenuButton {
		MenuButton(type: .system)
	}

	func updateUIView(_ button: MenuButton, context: Context) {
		button.configure(title: title, actions: actions, subtitle: subtitle, symbol: symbol, prominent: prominent, filled: filled, primaryAction: primaryAction, enabled: enabled, tint: UIColor(color.accent), fill: UIColor(color.fill))
	}

	func sizeThatFits(_ proposal: ProposedViewSize, uiView: MenuButton, context: Context) -> CGSize? {
		let width = max(EditorMenuTokens.minimumButtonSize, proposal.width ?? uiView.intrinsicContentSize.width)
		let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
		return CGSize(width: width, height: max(EditorMenuTokens.minimumRowHeight, size.height))
	}

	static func dismantleUIView(_ button: MenuButton, coordinator: ()) { button.cancelFocusReturn() }

	final class MenuButton: EditorMenuControl {
		private var actions: [EditorMenuAction] = []
		private var menuState: [ActionState] = []
		private var pendingAction: (() -> Void)?
		private var primaryAction: (() -> Void)?
		private var prominent = true
		private var filled = false
		private struct ActionState: Equatable {
			let id: String
			let title: String
			let enabled: Bool
			let destructive: Bool
		}
		private let face = CAGradientLayer()
		private let bevel = CAGradientLayer()
		private let bevelMask = CAShapeLayer()
		private let outline = CAShapeLayer()

		override init(frame: CGRect) {
			super.init(frame: frame)
			showsMenuAsPrimaryAction = true
			preferredMenuElementOrder = .fixed
			var appearance = UIButton.Configuration.plain()
			appearance.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
			appearance.titleAlignment = .center
			appearance.titleLineBreakMode = .byWordWrapping
			appearance.subtitleLineBreakMode = .byWordWrapping
			configuration = appearance
			titleLabel?.numberOfLines = 0
			titleLabel?.adjustsFontForContentSizeCategory = true
			addTarget(self, action: #selector(activatePrimary), for: .primaryActionTriggered)
			face.cornerRadius = 4
			face.cornerCurve = .continuous
			layer.insertSublayer(face, at: 0)
			bevel.mask = bevelMask
			layer.insertSublayer(bevel, above: face)
			layer.insertSublayer(outline, above: bevel)
			registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitPreferredContentSizeCategory.self]) { (button: MenuButton, _: UITraitCollection) in
				button.setNeedsUpdateConfiguration()
				button.setNeedsLayout()
				button.invalidateIntrinsicContentSize()
			}
		}

		required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

		func configure(title: String, actions: [EditorMenuAction], subtitle: String?, symbol: String?, prominent: Bool, filled: Bool, primaryAction: (() -> Void)?, enabled: Bool, tint: UIColor, fill: UIColor) {
			self.actions = actions
			self.primaryAction = primaryAction
			self.prominent = prominent
			self.filled = filled
			if filled {
				configuration = .filled()
				configuration?.buttonSize = .large
				configuration?.titleLineBreakMode = .byWordWrapping
				configuration?.baseBackgroundColor = fill
			}
			showsMenuAsPrimaryAction = primaryAction == nil
			isEnabled = enabled
			tintColor = tint
			accessibilityLabel = title
			configuration?.title = title
			configuration?.subtitle = subtitle
			configuration?.image = symbol.flatMap { UIImage(systemName: $0) }
			configuration?.imagePadding = EditorMenuTokens.labelSpacing
			configuration?.titleAlignment = prominent ? .center : .leading
			contentHorizontalAlignment = prominent ? .center : .leading
			face.isHidden = !prominent || filled
			bevel.isHidden = !prominent || filled
			outline.isHidden = !prominent || filled
			refreshMenu()
			accessibilityCustomActions = actions.filter(\.enabled).map { action in
				UIAccessibilityCustomAction(name: action.title) { [weak self] _ in
					guard let self, self.isEnabled else { return false }
					self.performAction(id: action.id)
					return true
				}
			}
			setNeedsUpdateConfiguration()
			invalidateIntrinsicContentSize()
		}

		private func refreshMenu() {
			let state = actions.map { ActionState(id: $0.id, title: $0.title, enabled: $0.enabled, destructive: $0.destructive) }
			guard !menuIsOpen, menuState != state else { return }
			menuState = state
			menu = UIMenu(children: actions.map { action in
				var attributes: UIMenuElement.Attributes = []
				if !action.enabled { attributes.insert(.disabled) }
				if action.destructive { attributes.insert(.destructive) }
				return UIAction(title: action.title, attributes: attributes) { [weak self] _ in self?.performAction(id: action.id) }
			})
		}

		@objc private func activatePrimary() { primaryAction?() }

		private func performAction(id: String) {
			guard let action = actions.first(where: { $0.id == id && $0.enabled }) else { return }
			if menuIsOpen { pendingAction = action.perform }
			else { action.perform() }
		}

		override func cancelFocusReturn() {
			super.cancelFocusReturn()
			pendingAction = nil
		}

		override func menuWillOpen() { setNeedsLayout() }
		override func menuDidClose() {
			refreshMenu()
			setNeedsLayout()
			let action = pendingAction
			pendingAction = nil
			// Execute only after UIKit has finished dismissing its menu.
			if window != nil { action?() }
		}

		override func updateConfiguration() {
			super.updateConfiguration()
			let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
			let ink = isEnabled ? (filled ? UIColor.white : tintColor) : UIColor(EditorTheme.disabledInk)
			configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
				var result = attributes
				result.font = font
				result.foregroundColor = ink
				return result
			}
			setNeedsLayout()
		}

		override func layoutSubviews() {
			super.layoutSubviews()
			let highContrast = traitCollection.accessibilityContrast == .high
			let pressed = isHighlighted || menuIsOpen
			CATransaction.begin()
			CATransaction.setDisableActions(true)
			face.frame = bounds.insetBy(dx: 2, dy: 2)
			face.colors = [UIColor(pressed ? EditorTheme.faceBottom : EditorTheme.faceTop), UIColor(pressed ? EditorTheme.pressedBottom : EditorTheme.faceBottom)]
				.map { $0.resolvedColor(with: traitCollection).cgColor }
			bevel.frame = face.frame
			bevel.colors = [UIColor.white.withAlphaComponent(pressed ? 0.02 : 0.06).cgColor, UIColor.black.withAlphaComponent(0.04).cgColor]
			bevelMask.frame = bevel.bounds
			bevelMask.path = UIBezierPath(roundedRect: bevel.bounds.insetBy(dx: highContrast ? 2 : 1, dy: highContrast ? 2 : 1), cornerRadius: 4).cgPath
			bevelMask.fillColor = UIColor.clear.cgColor
			bevelMask.strokeColor = UIColor.white.cgColor
			bevelMask.lineWidth = 1
			outline.frame = face.frame
			outline.path = UIBezierPath(roundedRect: outline.bounds.insetBy(dx: 1, dy: 1), cornerRadius: 4).cgPath
			outline.fillColor = UIColor.clear.cgColor
			outline.strokeColor = UIColor(EditorTheme.controlOutline).resolvedColor(with: traitCollection).cgColor
			outline.lineWidth = highContrast ? 2 : 1
			outline.lineDashPattern = isEnabled ? nil : [3, 2]
			CATransaction.commit()
		}

	}
}
