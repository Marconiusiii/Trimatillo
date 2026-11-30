import SwiftUI
import AVFoundation

struct AudioFileShareSheet: UIViewControllerRepresentable {
	let file: ExportFile
	let finish: (Error?) -> Void
	func makeUIViewController(context: Context) -> UIActivityViewController {
		let controller = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
		controller.completionWithItemsHandler = { _, _, _, error in finish(error) }
		return controller
	}
	func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct WaveformExportSheet: View {
	@ObservedObject var session: CuttingBoardSession
	@Environment(\.dismiss) private var dismiss
	@State private var name: String
	@State private var format = WaveformImageFormat.svg
	@State private var options = WaveformImageOptions()
	@State private var busy = false
	@State private var file: ExportFile?
	@State private var error: String?
	@State private var job: Task<Void, Never>?
	@FocusState private var typing: Bool
	@AccessibilityFocusState private var exportFocused: Bool

	init(session: CuttingBoardSession) {
		self.session = session
		_name = State(initialValue: (session.title as NSString).deletingPathExtension + "-waveform")
	}
	var body: some View {
		NavigationStack {
			Form {
				TextField("", text: $name).focused($typing).submitLabel(.done).onSubmit { typing = false }.editorFieldLabel("Filename")
				Picker("Format", selection: $format) {
					ForEach(WaveformImageFormat.allCases, id: \.self) { Text($0.title).tag($0) }
				}.pickerStyle(.menu)
				Picker("Waveform Height", selection: $options.height) {
					ForEach(WaveformImageOptions.Height.allCases, id: \.self) { Text($0.rawValue).tag($0) }
				}.pickerStyle(.menu)
				Picker("Sample Detail", selection: $options.detail) {
					ForEach(WaveformImageOptions.Detail.allCases, id: \.self) { Text($0.title).tag($0) }
				}.pickerStyle(.menu)
				Button("Export", action: export).accessibilityFocused($exportFocused)
			}
			.editorListMargins()
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Close") { job?.cancel(); dismiss() } }
				ToolbarItem(placement: .principal) { Text("Export Waveform Image").font(.headline).accessibilityAddTraits(.isHeader) }
				ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Dismiss Keyboard") { typing = false } }
			}
		}
		.editorAppearance()
		.disabled(busy).accessibilityHidden(busy)
		.overlay { if busy { LoadingStatusView("Exporting waveform image") { job?.cancel(); busy = false } } }
		.sheet(item: $file, onDismiss: { exportFocused = true }) { file in
			AudioFileShareSheet(file: file) { problem in self.file = nil; if let problem { error = problem.localizedDescription } }
		}
		.alert("Could Not Export Waveform", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
			Button("OK") { error = nil }
		} message: { Text(error ?? "") }
		.onDisappear { job?.cancel() }
	}
	private func export() {
		guard !busy else { return }
		let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !name.isEmpty, !name.contains("/"), !name.contains(":"), !name.contains("\\") else { error = "Enter a filename without slashes or colons."; return }
		typing = false
		session.releaseAudio()
		busy = true
		job = Task {
			do {
				let (asset, mix) = try session.waveformExportAsset()
				let output = try await WaveformImageExporter.export(asset: asset, mix: mix, format: format, options: options, name: name)
				try Task.checkCancellation()
				busy = false
				file = output
			} catch {
				guard !Task.isCancelled else { return }
				busy = false
				self.error = error.localizedDescription
			}
		}
	}
}

struct ClipMixerSheet: View {
	@ObservedObject var session: CuttingBoardSession
	@Environment(\.dismiss) private var dismiss
	var body: some View {
		NavigationStack {
			Form {
				Button(session.rate == 0 ? "Play" : "Pause") { session.toggle() }
				ClipMixSlider(title: "Volume", value: session.clipMix.volumeDB, range: -60...12, step: 0.5, display: decibels) { value, commit in change(\.volumeDB, value, "Volume", commit) }
				Toggle("Mute", isOn: Binding(get: { session.clipMix.muted }, set: { change(\.muted, $0, "Mute", true) }))
				stereo("Pan", key: \.pan, range: -1...1)
				stereo("Stereo Balance", key: \.balance, range: -1...1)
				stereo("Stereo Width", key: \.width, range: 0...2)
				Picker("Channel Routing", selection: Binding(get: { session.clipMix.stereo.routing }, set: {
					var mix = session.clipMix; mix.stereo.routing = $0; session.setClipMix(mix, action: "Channel Routing", commit: true)
				})) { ForEach(TrackChannelRouting.allCases) { Text($0.title).tag($0) } }.pickerStyle(.menu)
				ClipMixSlider(title: "Master Volume", value: session.clipMix.masterDB, range: -60...12, step: 0.5, display: decibels) { value, commit in change(\.masterDB, value, "Master Volume", commit) }
				Button("Reset Mix") { session.setClipMix(.neutral, action: "Reset Mix", commit: true); UIAccessibility.post(notification: .announcement, argument: "Mix reset") }
			}
			.editorListMargins()
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
				ToolbarItem(placement: .principal) { Text("Mixer").font(.headline).accessibilityAddTraits(.isHeader) }
			}
		}
		.editorAppearance()
		.accessibilityAction(.magicTap) { session.toggle() }
	}
	private func decibels(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) + " dB" }
	private func change<T>(_ key: WritableKeyPath<ClipAudioMix, T>, _ value: T, _ action: String, _ commit: Bool) {
		var mix = session.clipMix; mix[keyPath: key] = value; session.setClipMix(mix, action: action, commit: commit)
	}
	private func stereo(_ title: String, key: WritableKeyPath<TrackStereoMix, Double>, range: ClosedRange<Double>) -> some View {
		ClipMixSlider(title: title, value: session.clipMix.stereo[keyPath: key], range: range, step: 0.01, display: {
			let percent = Int(($0 * 100).rounded())
			if key == \.width { return percent == 0 ? "Mono" : percent == 100 ? "Original" : "\(percent)%" }
			return percent == 0 ? "Center" : "\(abs(percent))% " + (percent < 0 ? "left" : "right")
		}) { value, commit in
			var mix = session.clipMix; mix.stereo[keyPath: key] = value; session.setClipMix(mix, action: title, commit: commit)
		}
	}
}

private struct ClipMixSlider: View {
	let title: String
	let value: Double
	let range: ClosedRange<Double>
	let step: Double
	let display: (Double) -> String
	let change: (Double, Bool) -> Void
	@State private var dragging = false
	@State private var draft: Double?
	var body: some View {
		VStack {
			LabeledContent(title, value: display(draft ?? value)).accessibilityHidden(true)
			Slider(value: Binding(get: { draft ?? value }, set: { next in
				if dragging { draft = next }; change(next, !dragging)
			}), in: range, step: step, onEditingChanged: { editing in if editing { dragging = true } else { finish() } }) { Text(title) }
				.frame(minHeight: 48).accessibilityValue(display(draft ?? value))
		}.onDisappear { finish() }
	}
	private func finish() { dragging = false; if let draft { change(draft, true); self.draft = nil } }
}
