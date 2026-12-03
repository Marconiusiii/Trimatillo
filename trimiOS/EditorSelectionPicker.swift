import SwiftUI

struct EditorSelectionPicker<Selection: RawRepresentable & CaseIterable & Hashable>: View where Selection.RawValue == String {
	let title: String
	let hint: String
	@Binding var selection: Selection

	init(_ title: String, selection: Binding<Selection>, hint: String) {
		self.title = title
		self.hint = hint
		_selection = selection
	}

	var body: some View {
		Picker(title, selection: $selection) {
			ForEach(Array(Selection.allCases), id: \.self) { option in
				Text(option.rawValue).tag(option)
			}
		}
		.pickerStyle(.menu)
		.frame(minHeight: 48)
		.accessibilityHint(Text(hint))
	}
}
