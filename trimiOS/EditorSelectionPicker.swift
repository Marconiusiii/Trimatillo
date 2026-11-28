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

	private var actions: [EditorMenuAction] {
		Selection.allCases.map { option in
			EditorMenuAction(option.rawValue) { selection = option }
		}
	}

	var body: some View {
		Menu { EditorMenuAction.buttons(actions) } label: {
			VStack(alignment: .leading) {
				Text(title)
				Text(selection.rawValue)
			}
			.editorTouchRow(alignment: .leading)
		}
		.contextMenu { EditorMenuAction.buttons(actions) }
		.editorMenuActions(title, actions)
		.accessibilityValue(Text(selection.rawValue))
		.accessibilityHint(Text(hint))
	}
}
