import SwiftUI

// Supply an explicit ID when labels can repeat (for example, dated recordings).
struct EditorMenuAction: Identifiable {
	let title: String
	let perform: () -> Void
	let id: String
	let enabled: Bool
	let destructive: Bool

	init(_ title: String, id: String? = nil, enabled: Bool = true, destructive: Bool = false, _ perform: @escaping () -> Void) {
		self.id = id ?? title
		self.enabled = enabled
		self.destructive = destructive
		self.title = title
		self.perform = perform
	}

	static func buttons(_ actions: [Self]) -> some View {
		ForEach(actions) { action in
			Button(action.title, role: action.destructive ? .destructive : nil, action: action.perform).disabled(!action.enabled)
		}
	}
}
