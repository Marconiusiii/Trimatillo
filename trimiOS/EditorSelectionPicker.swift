import SwiftUI

struct EditorSelectionPicker<Selection: Hashable>: View {
	let title: String
	let hint: String
	@Binding var selection: Selection
	let options: [Selection]
	let label: (Selection) -> String
	@AppStorage("controlColor", store: EditorPreferences.shared) private var color = ControlColor.teal

	init(_ title: String, selection: Binding<Selection>, options: [Selection], label: @escaping (Selection) -> String, hint: String = "") {
		self.title = title
		self.hint = hint
		_selection = selection
		self.options = options
		self.label = label
	}

	var body: some View {
		HStack {
			Text(title).accessibilityHidden(true)
			Spacer(minLength: EditorSelectionMenuTokens.labelSpacing)
			EditorSelectionMenu(title: title, selection: $selection, options: options, label: label, tint: color.accent)
				.fixedSize(horizontal: false, vertical: true)
				.accessibilityHint(Text(hint))
		}
		.frame(minHeight: EditorSelectionMenuTokens.minimumRowHeight)
	}
}

extension EditorSelectionPicker where Selection: RawRepresentable & CaseIterable, Selection.RawValue == String {
	init(_ title: String, selection: Binding<Selection>, options: [Selection] = Array(Selection.allCases), hint: String = "") {
		self.init(title, selection: selection, options: options, label: { $0.rawValue }, hint: hint)
	}
}
