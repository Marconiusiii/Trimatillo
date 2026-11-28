import SwiftUI
import UIKit

struct EditorSelectionPicker<Selection: RawRepresentable & CaseIterable & Hashable>: UIViewRepresentable where Selection.RawValue == String {
	let title: String
	@Binding var selection: Selection
	@AppStorage("controlColor", store: EditorPreferences.shared) private var color = ControlColor.teal

	init(_ title: String, selection: Binding<Selection>) {
		self.title = title
		_selection = selection
	}

	func makeUIView(context: Context) -> EditorSelectionButton { EditorSelectionButton(type: .system) }

	func updateUIView(_ button: EditorSelectionButton, context: Context) {
		button.configure(title: title, options: Selection.allCases.map(\.rawValue), selected: selection.rawValue,
			enabled: context.environment.isEnabled, tint: UIColor(color.accent)) { raw in
			if let value = Selection(rawValue: raw) { selection = value }
		}
	}

	func sizeThatFits(_ proposal: ProposedViewSize, uiView: EditorSelectionButton, context: Context) -> CGSize? {
		let width = proposal.width ?? uiView.intrinsicContentSize.width
		let size = uiView.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
			withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
		return CGSize(width: width, height: max(48, size.height))
	}
}

final class EditorSelectionButton: UIButton {
	private var fieldTitle = ""
	private var options: [String] = []
	private var selectedValue = ""
	private var displayedOptions: [String] = []
	private var displayedSelection = ""
	private var menuVisible = false
	private var returnFocus = false
	private var pendingSelection: String?
	private var choose: ((String) -> Void)?

	override init(frame: CGRect) {
		super.init(frame: frame)
		showsMenuAsPrimaryAction = true
		changesSelectionAsPrimaryAction = true
		preferredMenuElementOrder = .fixed
		contentHorizontalAlignment = .leading
		var appearance = UIButton.Configuration.plain()
		appearance.indicator = .popup
		appearance.titleAlignment = .leading
		appearance.titleLineBreakMode = .byWordWrapping
		appearance.subtitleLineBreakMode = .byWordWrapping
		appearance.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0)
		configuration = appearance
		titleLabel?.numberOfLines = 0
		titleLabel?.adjustsFontForContentSizeCategory = true
		registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: EditorSelectionButton, _: UITraitCollection) in
			button.setNeedsUpdateConfiguration()
			button.invalidateIntrinsicContentSize()
		}
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) { fatalError() }

	func configure(title: String, options: [String], selected: String, enabled: Bool, tint: UIColor, choose: @escaping (String) -> Void) {
		fieldTitle = title
		self.options = options
		self.selectedValue = selected
		self.choose = choose
		if isEnabled != enabled { isEnabled = enabled }
		if tintColor != tint { tintColor = tint }
		guard !menuVisible else { return }
		refreshSelection()
	}

	private func refreshSelection() {
		if accessibilityLabel != fieldTitle { accessibilityLabel = fieldTitle }
		if accessibilityValue != selectedValue { accessibilityValue = selectedValue }
		if displayedOptions != options || displayedSelection != selectedValue {
			displayedOptions = options
			displayedSelection = selectedValue
			menu = UIMenu(options: .singleSelection, children: options.map { option in
				UIAction(title: option, state: option == selectedValue ? .on : .off) { [weak self] _ in
					self?.pendingSelection = option
				}
			})
		}
		setNeedsUpdateConfiguration()
	}

	override func updateConfiguration() {
		super.updateConfiguration()
		configuration?.title = fieldTitle
		configuration?.subtitle = pendingSelection ?? selectedValue
		configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
			var result = attributes
			result.font = UIFont.preferredFont(forTextStyle: .body)
			return result
		}
		configuration?.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
			var result = attributes
			result.font = UIFont.preferredFont(forTextStyle: .body)
			return result
		}
	}

	override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willDisplayMenuFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
		menuVisible = true
		returnFocus = UIAccessibility.isVoiceOverRunning
		pendingSelection = nil
		super.contextMenuInteraction(interaction, willDisplayMenuFor: configuration, animator: animator)
	}

	override func contextMenuInteraction(_ interaction: UIContextMenuInteraction, willEndFor configuration: UIContextMenuConfiguration, animator: (any UIContextMenuInteractionAnimating)?) {
		super.contextMenuInteraction(interaction, willEndFor: configuration, animator: animator)
		let complete = { [weak self] in
			guard let self else { return }
			self.menuVisible = false
			let choice = self.pendingSelection
			self.pendingSelection = nil
			if let choice { self.selectedValue = choice }
			self.refreshSelection()
			if let choice { self.choose?(choice) }
			defer { self.returnFocus = false }
			guard self.returnFocus, UIAccessibility.isVoiceOverRunning,
				self.window != nil, !self.isHidden, self.isEnabled else { return }
			UIAccessibility.post(notification: .layoutChanged, argument: self)
		}
		if let animator { animator.addCompletion(complete) } else { complete() }
	}
}
