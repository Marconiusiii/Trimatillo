import AVFoundation
import SwiftUI

struct StillImageEditor: View {
	let project: EditingProject
	let source: ProjectMediaSource
	let clip: ProjectPlacement?
	let session: CuttingBoardSession
	let previewTrack: TimelineTrack
	let previewStart: CMTime
	let save: (EditingProject, String) throws -> Void
	@Environment(\.dismiss) private var dismiss
	@FocusState private var typing: Bool
	@State private var durationText: String
	@State private var settings: ClipCompositing
	@State private var previewProject: EditingProject?
	@State private var error: String?

	init(project: EditingProject, source: ProjectMediaSource, clip: ProjectPlacement?, session: CuttingBoardSession, previewTrack: TimelineTrack, previewStart: CMTime,
		save: @escaping (EditingProject, String) throws -> Void) {
		self.project = project
		self.source = source
		self.clip = clip
		self.session = session
		self.previewTrack = previewTrack
		self.previewStart = previewStart
		self.save = save
		_durationText = State(initialValue: session.duration.seconds.formatted(.number.precision(.fractionLength(0...2)).grouping(.never)))
		_settings = State(initialValue: clip?.compositing ?? source.imageCompositing ?? ClipCompositing())
	}

	private func duration() throws -> Double {
		guard let seconds = try? Double(durationText, format: .number), seconds.isFinite, (0.01...86400).contains(seconds) else {
			throw ProjectFailure("Enter a duration from 0.01 to 86400 seconds.")
		}
		return seconds
	}

	private func draft(preview: Bool) throws -> EditingProject {
		let seconds = try duration()
		var next = project
		guard let index = next.sources.firstIndex(where: { $0.id == source.id }) else { throw ProjectFailure("Reopen the image from Project Media.") }
		if clip == nil {
			next.sources[index].duration = ProjectTime(seconds: seconds)
			next.sources[index].imageCompositing = settings
		}
		if let clip {
			guard let track = next.tracks.first(where: { $0.id == clip.trackID }) else { throw ProjectFailure("Reopen the clip from its track.") }
			try next.place(next.sources[index], ranges: [CMTimeRange(start: .zero, duration: ProjectTime(seconds: seconds).time)],
				at: clip.start.time, on: track, mode: .update, replacing: clip.id, omitAudio: true)
			if let position = next.placements.firstIndex(where: { $0.id == clip.id }) { next.placements[position].compositing = settings }
		} else if preview {
			try next.place(next.sources[index], ranges: [CMTimeRange(start: .zero, duration: ProjectTime(seconds: seconds).time)],
				at: previewStart, on: previewTrack, mode: .split, omitAudio: true)
		}
		next.cleanTransitions()
		return next
	}

	var body: some View {
		NavigationStack {
			Form {
				TextField("", text: $durationText).keyboardType(.decimalPad).focused($typing).editorFieldLabel("Duration in Seconds")
				ImageAppearanceControls(settings: $settings,
					imageSize: CGSize(width: source.picture?.width ?? 1920, height: source.picture?.height ?? 1080),
					frameSize: CGSize(width: (project.picture ?? source.picture)?.width ?? 1920, height: (project.picture ?? source.picture)?.height ?? 1080)) { typing = false }
				Button("Preview") {
					typing = false
					do { previewProject = try draft(preview: true) } catch { self.error = error.localizedDescription }
				}
			}
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
				ToolbarItem(placement: .principal) { Text("Image Settings").font(.headline).accessibilityAddTraits(.isHeader) }
				ToolbarItem(placement: .confirmationAction) {
					Button("Save") {
						do {
							let next = try draft(preview: false)
							try session.setImageDuration(try duration())
							try save(next, "Image Settings")
							if let image = session.originalStillImage, let picture = project.picture ?? source.picture {
								let size = CGSize(width: picture.width, height: picture.height)
								session.setImagePreview(settings.applyStill(image, rect: CGRect(origin: .zero, size: size)), size: size, frame: project.frame)
							}
							dismiss()
						} catch { self.error = error.localizedDescription }
					}
				}
				ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Dismiss Keyboard") { typing = false } }
			}
			.sheet(item: $previewProject) { draft in
				GeneratorProjectPreview(project: draft, start: clip?.start.time ?? previewStart, title: "Image Preview")
			}
			.alert("Could Not Apply Image Settings", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
				Button("OK", role: .cancel) { error = nil }
			} message: { Text(error ?? "") }
		}
		.editorAppearance()
	}
}

struct ImageSizingPicker: View {
	@Binding var settings: ClipCompositing
	var body: some View {
		Picker("Sizing", selection: Binding(get: { settings.imageSizing ?? .fit }, set: { settings.imageSizing = $0 })) {
			ForEach(ClipCompositing.ImageSizing.allCases, id: \.self) { Text($0.rawValue).tag($0) }
		}
	}
}
