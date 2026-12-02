import AVFoundation
import CoreImage
import SwiftUI

struct SourceImageBoard: Identifiable {
	let id = UUID()
	let source: ProjectMediaSource
	let image: CIImage
	let preview: UIImage
	let size: CGSize
}

private struct ImagePlacementDraft: Identifiable {
	let id = UUID()
	let seconds: Double
	let settings: ClipCompositing
}

struct ImageCuttingBoard: View {
	let request: SourceImageBoard
	let feedback: PlacementFeedback
	let previewStart: CMTime
	let projectPreview: (Double, ClipCompositing) throws -> EditingProject
	let close: () -> Void
	let append: (Double, ClipCompositing) throws -> Void
	let placementSheet: (Double, ClipCompositing, @escaping () -> Void) -> AnyView
	@State private var settings: ClipCompositing
	@State private var durationText: String
	@State private var placement: ImagePlacementDraft?
	@State private var previewProject: EditingProject?
	@AccessibilityFocusState private var previewFocused: Bool
	@State private var error: String?
	@FocusState private var typing: Bool
	@AccessibilityFocusState private var placementFocused: Bool

	init(request: SourceImageBoard, feedback: PlacementFeedback, previewStart: CMTime, projectPreview: @escaping (Double, ClipCompositing) throws -> EditingProject, close: @escaping () -> Void,
		append: @escaping (Double, ClipCompositing) throws -> Void,
		placementSheet: @escaping (Double, ClipCompositing, @escaping () -> Void) -> AnyView) {
		self.request = request
		self.feedback = feedback
		self.previewStart = previewStart
		self.projectPreview = projectPreview
		self.close = close
		self.append = append
		self.placementSheet = placementSheet
		let settings = request.source.imageCompositing ?? ClipCompositing()
		_settings = State(initialValue: settings)
		_durationText = State(initialValue: request.source.duration.seconds.formatted(.number.precision(.fractionLength(0...2)).grouping(.never)))
	}

	private func duration() throws -> Double {
		guard let seconds = try? Double(durationText, format: .number), seconds.isFinite, (0.01...86400).contains(seconds) else {
			throw ProjectFailure("Enter a duration from 0.01 to 86400 seconds.")
		}
		return seconds
	}

	var body: some View {
		NavigationStack {
			Form {
				ImageBoardPreview(request: request, settings: settings) { error = $0 }
				TextField("", text: $durationText).keyboardType(.decimalPad).focused($typing).editorFieldLabel("Duration in Seconds")
				ImageAppearanceControls(settings: $settings, imageSize: request.image.extent.size, frameSize: request.size) { typing = false }
				Button("Preview in Project") {
					typing = false
					do { previewProject = try projectPreview(try duration(), settings) }
					catch { self.error = error.localizedDescription }
				}.accessibilityFocused($previewFocused)
				PlacementStatusView(feedback: feedback)
				Button("Append") {
					typing = false
					do { try append(try duration(), settings) } catch { self.error = error.localizedDescription }
				}
				Button("Add at Playhead") {
					typing = false
					do { placement = ImagePlacementDraft(seconds: try duration(), settings: settings) }
					catch { self.error = error.localizedDescription }
				}.accessibilityFocused($placementFocused)
			}
			.editorListMargins()
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .topBarLeading) { Button("Close", action: close) }
				ToolbarItem(placement: .principal) { Text("Image Cutting Board").font(.headline).accessibilityAddTraits(.isHeader) }
				ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Dismiss Keyboard") { typing = false } }
			}
			.sheet(item: $previewProject, onDismiss: { previewFocused = true }) { project in
				GeneratorProjectPreview(project: project, start: previewStart, title: "Image Preview")
			}
			.sheet(item: $placement, onDismiss: { placementFocused = true }) { draft in
				placementSheet(draft.seconds, draft.settings) { placement = nil }
			}
			.alert("Could Not Prepare Image Clip", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
				Button("OK", role: .cancel) { error = nil }
			} message: { Text(error ?? "") }
		}
		.editorAppearance()
	}
}

private struct ImageBoardPreview: View {
	let request: SourceImageBoard
	let settings: ClipCompositing
	let reportError: (String) -> Void
	@State private var preview: UIImage
	@State private var renderedSettings: ClipCompositing

	init(request: SourceImageBoard, settings: ClipCompositing, reportError: @escaping (String) -> Void) {
		self.request = request
		self.settings = settings
		self.reportError = reportError
		_preview = State(initialValue: request.preview)
		_renderedSettings = State(initialValue: request.source.imageCompositing ?? ClipCompositing())
	}

	var body: some View {
		Image(uiImage: preview).resizable()
			.aspectRatio(request.size.width / request.size.height, contentMode: .fit)
			.allowedDynamicRange(.high)
			.accessibilityLabel(request.source.displayName)
			.task(id: settings) {
				guard settings != renderedSettings else { return }
				let current = settings
				do {
					let result = try await ImageBoardRenderer.preview(request.image, settings: current, size: request.size)
					try Task.checkCancellation()
					preview = result
					renderedSettings = current
				} catch { if !Task.isCancelled { reportError(error.localizedDescription) } }
			}
	}
}

struct ImageAppearanceControls: View {
	@State private var resetRevision = 0
	@Binding var settings: ClipCompositing
	let imageSize: CGSize
	let frameSize: CGSize
	var dismissKeyboard: () -> Void
	var body: some View {
		Toggle("Transparent Background", isOn: Binding(get: { settings.imageTransparent ?? true }, set: { settings.imageTransparent = $0 }))
		if settings.imageTransparent == false {
			GeneratorColorButton(title: "Background Color", color: Binding(get: { settings.imageBackground ?? .black }, set: { settings.imageBackground = $0 }), willOpen: {
				dismissKeyboard()
				UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
			})
		}
		ImageSizingPicker(settings: $settings)
		EditorSelectionPicker("Position", selection: $settings.position, hint: "Changes the initial image position.")
		CompositingPercentSlider("Scale", value: Binding(get: { settings.scale }, set: {
			settings.setScale($0, imageSize: imageSize, frame: CGRect(origin: .zero, size: frameSize), still: true)
		}), range: 0...400)
		CompositingPercentSlider("Rotation", value: Binding(get: { settings.rotation ?? 0 }, set: {
			settings.setRotation($0, imageSize: imageSize, frame: CGRect(origin: .zero, size: frameSize))
		}), range: -180...180, unit: " degrees")
		Toggle("Flip Horizontally", isOn: Binding(get: { settings.flippedHorizontally ?? false }, set: { settings.flippedHorizontally = $0 }))
		CompositingPercentSlider("Horizontal Offset", value: $settings.horizontal, range: -200...200)
			.accessibilityHint("Adjusts horizontal position of the image.")
		CompositingPercentSlider("Vertical Offset", value: $settings.vertical, range: -200...200)
			.accessibilityHint("Adjusts vertical position of the image.")
		CompositingPercentSlider("Opacity", value: $settings.opacity, range: 0...100)
		EditorSelectionPicker("Blend Mode", selection: $settings.blend, hint: "Changes how the image blends with the content beneath it.")
		Button("Reset Values") {
			settings = ClipCompositing()
			resetRevision += 1
		}
		.task(id: resetRevision) {
			guard resetRevision > 0 else { return }
			do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
			guard !Task.isCancelled else { return }
			let message = NSAttributedString(string: "Values reset", attributes: [.accessibilitySpeechQueueAnnouncement: true])
			UIAccessibility.post(notification: .announcement, argument: message)
		}
	}
}

nonisolated enum ImageBoardRenderer {
	private static let renderer = ImageBoardPreviewRenderer()
	static func preview(_ image: CIImage, settings: ClipCompositing, size: CGSize) async throws -> UIImage {
		try await renderer.preview(image, settings: settings, size: size)
	}
}

private actor ImageBoardPreviewRenderer {
	private let context = CIContext(options: [.workingColorSpace: MediaExportSupport.hdrWorkingSpace, .workingFormat: CIFormat.RGBAh, .cacheIntermediates: false])
	func preview(_ image: CIImage, settings: ClipCompositing, size: CGSize) throws -> UIImage {
		try Task.checkCancellation()
		let bounds = CGRect(origin: .zero, size: size)
		let scale = min(1, 1600 / max(size.width, size.height))
		var rendered = settings.applyStill(image, rect: bounds).transformed(by: .init(scaleX: scale, y: scale))
		if #available(iOS 26.0, *) { rendered = rendered.settingContentHeadroom(max(1, image.contentHeadroom)) }
		guard let cg = context.createCGImage(rendered, from: rendered.extent, format: .RGBAh, colorSpace: MediaExportSupport.hdrWorkingSpace) else {
			throw ProjectFailure("Could not prepare the image preview. Close the Image Cutting Board and reopen the image.")
		}
		try Task.checkCancellation()
		return UIImage(cgImage: cg)
	}
}
