import MessageUI
import StoreKit
import SwiftUI
import UIKit

struct SettingsView: View {
	@ObservedObject var support: SupportStore
	var openProjectIDs: Set<UUID> = []
	@Environment(\.dismiss) private var dismiss
	@Environment(\.openURL) private var openURL
	@AppStorage("showAudioWaveforms", store: EditorPreferences.shared) private var showAudioWaveforms = false
	@AppStorage("shakeToUndo", store: EditorPreferences.shared) private var shake = true
	@AppStorage("controlColor", store: EditorPreferences.shared) private var color = ControlColor.teal
	@AppStorage("muteWhileScrubbing", store: EditorPreferences.shared) private var muteWhileScrubbing = false
	@State private var composing = false
	@State private var mailFailed = false
	@AccessibilityFocusState private var feedbackFocused: Bool

	@Environment(\.scenePhase) private var scenePhase
	@AccessibilityFocusState(for: .voiceOver) private var focusedOption: String?
	@State private var selectedOption: String?
	@State private var returnFocus: String?
	@State private var confirmation: SupportStore.Receipt?
	@State private var notice: String?

	var body: some View {
		NavigationStack {
			Form {
				Section {
					SettingsPreferencePicker("Appearance", key: "appearance", defaultValue: EditorAppearance.system)
					SettingsPreferencePicker("Control Color", key: "controlColor", defaultValue: ControlColor.teal)
					Toggle("Show Audio Waveforms", isOn: $showAudioWaveforms)
					.tint(color.accent)
				} header: { heading("Appearance") }
				Section {
					SettingsPreferencePicker("Timecode", key: "timecodeFormat", defaultValue: TimecodeFormat.milliseconds)
					SettingsPreferencePicker("Direct Touch Scrubbing", key: "directTouchScrubbing", defaultValue: DirectTouchScrubbing.absolute)
					Toggle("Mute While Scrubbing", isOn: $muteWhileScrubbing)
					Toggle("Shake to Undo", isOn: $shake)
				} header: { heading("Editing") }
				Section {
					NavigationLink("Audio") { RecordingRouteSettings() }
					NavigationLink("Storage") { StorageSettingsView(support: support, openProjectIDs: openProjectIDs) }
				}
				supportSection
				Section {
					Button("Send App Feedback") {
						if MFMailComposeViewController.canSendMail() {
							composing = true
						} else if let url = MailComposerView.fallback {
							openURL(url) { if !$0 { mailFailed = true } }
						}
					}
					.accessibilityFocused($feedbackFocused)
					.sheet(isPresented: $composing, onDismiss: { feedbackFocused = true }) {
						MailComposerView { failed in
							composing = false
							mailFailed = failed
						}
					}
					Link("Privacy Policy", destination: URL(string: "https://marconius.com/trimatillo/privacy/")!)
						.accessibilityRemoveTraits(.isButton)
						.accessibilityAddTraits(.isLink)
				} header: { heading("About") } footer: {
					let year = Calendar(identifier: .gregorian).component(.year, from: Date())
					Text(verbatim: "© \(year) Marco Salsiccia, \(MailComposerView.version)")
				}
			}
			.tint(color.accent)
			.editorListMargins()
			.scrollContentBackground(.hidden)
			.background(EditorTheme.workspace)
			.navigationTitle("Settings")
			.toolbar {
				ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
			}
			.alert("Send App Feedback", isPresented: $mailFailed) {
				Button("OK") { feedbackFocused = true }
			} message: { Text("Email marco@marconius.com with your feedback.") }
		}
		.editorAppearance()
		.task { await support.load() }
		.task(id: scenePhase == .active && !support.purchasing ? returnFocus : nil) {
			guard scenePhase == .active, !support.purchasing, let returnFocus else { return }
			focusedOption = returnFocus
			self.returnFocus = nil
		}
		.sheet(item: $confirmation, onDismiss: { returnFocus = selectedOption }) { receipt in
			ScrollView {
				VStack(alignment: .leading, spacing: 16) {
					Text("Contribution Received").font(.title2).accessibilityAddTraits(.isHeader)
					Text(support.thankYou(for: receipt))
					Button("Done") { confirmation = nil }
				}
				.frame(maxWidth: .infinity, alignment: .leading)
				.padding()
			}
			.presentationBackground(EditorTheme.workspace)
			.editorAppearance()
		}
		.alert("Support Trimatillo", isPresented: Binding(get: { notice != nil }, set: {
			if !$0 { notice = nil; returnFocus = selectedOption }
		})) {
			Button("OK") {}
		} message: { Text(notice ?? "") }
	}

	private func heading(_ title: String) -> some View {
		Text(title).editorTouchRow(alignment: .leading).accessibilityAddTraits(.isHeader)
	}

	private var supportSection: some View {
		Section {
			Text("If Trimatillo helps you make the cut, you can support future updates with a one-time contribution. Thanks for pitching in!")
			if let latest = support.latest { Text(support.thankYou(for: latest)) }
			if support.catalogState == .loading || support.catalogState == .idle {
				ProgressView("Loading support options")
			}
			ForEach(SupportStore.options) { option in
				let product = support.products[option.id]
				Button {
					Task { await purchase(option) }
				} label: {
					LabeledContent(product?.displayName ?? option.name, value: product?.displayPrice ?? "Price unavailable")
				}
				.disabled(product == nil || support.purchasing)
				.accessibilityFocused($focusedOption, equals: option.id)
			}
			if support.catalogState == .incomplete {
				Text("Some support options could not be loaded.")
				Button("Retry") { Task { await support.load() } }
			}
		} header: {
			heading("Support Trimatillo")
		}
	}

	private func purchase(_ option: SupportStore.Option) async {
		selectedOption = option.id
		switch await support.buy(option) {
		case .received(let receipt): confirmation = receipt
		case .cancelled: returnFocus = option.id
		case .pending: notice = "Your purchase is waiting for approval."
		case .unverified: notice = "The App Store could not verify this purchase. Check your purchase history."
		case .failed: notice = "Could not complete the purchase. Check your App Store account and try again."
		}
	}
}

// Each preference row owns its stored selection independently of support and sheet state.
private struct SettingsPreferencePicker<Selection: RawRepresentable & CaseIterable & Hashable>: View where Selection.RawValue == String {
	let title: String
	@AppStorage private var selection: Selection
	@AppStorage("controlColor", store: EditorPreferences.shared) private var color = ControlColor.teal

	init(_ title: String, key: String, defaultValue: Selection) {
		self.title = title
		_selection = AppStorage(wrappedValue: defaultValue, key, store: EditorPreferences.shared)
	}

	var body: some View {
		HStack {
			Text(title).accessibilityHidden(true)
			Spacer(minLength: 12)
			SettingsSelectionMenu(title: title, selection: $selection, tint: color.accent)
				.fixedSize(horizontal: false, vertical: true)
		}
	}
}

private struct SettingsSelectionMenu<Selection: RawRepresentable & CaseIterable & Hashable>: UIViewRepresentable where Selection.RawValue == String {
	let title: String
	@Binding var selection: Selection
	let tint: Color
	@Environment(\.isEnabled) private var enabled

	func makeUIView(context: Context) -> SettingsSelectionButton {
		SettingsSelectionButton(type: .system)
	}

	func updateUIView(_ button: SettingsSelectionButton, context: Context) {
		button.configure(title: title, options: Selection.allCases.map(\.rawValue), selection: selection.rawValue,
			tint: UIColor(tint), enabled: enabled) { value in
			if let option = Selection(rawValue: value) { selection = option }
		}
	}

	func sizeThatFits(_ proposal: ProposedViewSize, uiView: SettingsSelectionButton, context: Context) -> CGSize? {
		let width = max(44, proposal.width ?? uiView.intrinsicContentSize.width)
		let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
		return CGSize(width: min(width, max(44, size.width)), height: max(44, size.height))
	}

	static func dismantleUIView(_ button: SettingsSelectionButton, coordinator: ()) {
		button.cancelFocusReturn()
	}
}

private final class SettingsSelectionButton: UIButton {
	private var options: [String] = []
	private var selection = ""
	private var menuOptions: [String] = []
	private var menuSelection: String?
	private var choose: ((String) -> Void)?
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

	func configure(title: String, options: [String], selection: String, tint: UIColor, enabled: Bool, choose: @escaping (String) -> Void) {
		self.options = options
		self.selection = selection
		self.choose = choose
		isEnabled = enabled
		tintColor = tint
		accessibilityLabel = title
		accessibilityValue = selection
		if configuration?.title != selection { configuration?.title = selection }
		refreshMenu()
	}

	private func refreshMenu() {
		// Keep UIKit's presented menu intact while selection and tint changes reach SwiftUI.
		guard !menuOpen, menuOptions != options || menuSelection != selection else { return }
		menuOptions = options
		menuSelection = selection
		menu = UIMenu(options: .singleSelection, children: options.map { value in
			UIAction(title: value, state: value == selection ? .on : .off) { [weak self] _ in
				guard let self else { return }
				self.selection = value
				self.menuSelection = value
				self.accessibilityValue = value
				self.choose?(value)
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
			self.accessibilityValue = self.selection
			UIAccessibility.post(notification: .layoutChanged, argument: self)
		}
		if let animator { animator.addCompletion(completion) } else { completion() }
	}
}

private struct StorageSettingsView: View {
	let support: SupportStore
	let openProjectIDs: Set<UUID>
	@Environment(\.scenePhase) private var phase
	@State private var sizes: (projects: Int64, temporary: Int64, available: Int64)?
	@State private var managing = false
	@State private var pending: EditingProject?
	@State private var opened: EditingProject?
	@State private var refreshing = 0
	@State private var clearing = false
	@State private var scanFailed = false
	@State private var failure: String?
	@AccessibilityFocusState private var manageFocused: Bool

	var body: some View {
		Form {
			if let sizes {
				LabeledContent("Projects", value: ProjectStorage.formatted(sizes.projects))
					.accessibilityElement(children: .combine)
				Button("Manage Projects") { managing = true }
					.accessibilityFocused($manageFocused)
				LabeledContent("Temporary Files", value: ProjectStorage.formatted(sizes.temporary))
					.accessibilityElement(children: .combine)
				if sizes.temporary > sizes.available {
					LabeledContent("In Use", value: ProjectStorage.formatted(sizes.temporary - sizes.available))
						.accessibilityElement(children: .combine)
				}
				Button("Clear Temporary Files") { clearing = true }
					.disabled(clearing || sizes.available == 0)
			} else if !scanFailed {
				ProgressView("Checking storage")
			} else {
				Button("Check Storage") { refreshing += 1 }
			}
		}
		.editorListMargins()
		.scrollContentBackground(.hidden)
		.background(EditorTheme.workspace)
		.navigationTitle("Storage")
		.task(id: refreshing) {
			do {
				let value = try await ProjectStorage.sizes()
				try Task.checkCancellation()
				sizes = value
				scanFailed = false
			} catch {
				if !Task.isCancelled { scanFailed = true; failure = "Could not read storage. Reopen Storage to check again." }
			}
		}
		.task(id: clearing) {
			guard clearing else { return }
			do { try await ProjectStorage.clearTemporaryFiles() }
			catch { failure = "Could not clear temporary files. Open Storage and try again." }
			clearing = false
			refreshing += 1
		}
		.onReceive(NotificationCenter.default.publisher(for: ProjectStorage.didClean)) { _ in refreshing += 1 }
		.onChange(of: phase) { _, phase in if phase == .active { refreshing += 1 } }
		.sheet(isPresented: $managing, onDismiss: {
			if let pending { opened = pending; self.pending = nil }
			else { manageFocused = true; refreshing += 1 }
		}) {
			ProjectLauncherView(mode: .open, openProjectIDs: openProjectIDs) { pending = $0 }
		}
		.fullScreenCover(item: $opened, onDismiss: { manageFocused = true; refreshing += 1 }) { project in
			ProjectWorkspaceView(project: project, support: support, openProjectIDs: openProjectIDs) { opened = nil }
		}
		.alert("Storage", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
			Button("OK") {}
		} message: { Text(failure ?? "") }
	}
}
