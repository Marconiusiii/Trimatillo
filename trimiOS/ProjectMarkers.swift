import AVFoundation
import SwiftUI

nonisolated enum ProjectMarkerKind: String, Codable, CaseIterable, Identifiable {
	case marker = "Marker", chapter = "Chapter"
	var id: Self { self }
}

nonisolated struct ProjectMarker: Codable, Equatable, Identifiable {
	var id = UUID()
	var index: Int
	var time: ProjectTime
	var title: String
	var kind: ProjectMarkerKind
}

nonisolated enum ChapterFileCodec {
	static func encode(_ markers: [ProjectMarker], duration: CMTime) throws -> String {
		let chapters = markers.filter { $0.kind == .chapter }.sorted {
			$0.time.time == $1.time.time ? $0.index < $1.index : $0.time.time < $1.time.time
		}
		guard chapters.count >= 3 else { throw ProjectFailure("Add at least three chapters before exporting YouTube chapters.") }
		guard chapters.first?.time.time == .zero else { throw ProjectFailure("Set the first chapter to the project start, 00:00.") }
		guard duration.isNumeric, duration.seconds.isFinite, duration.seconds < Double(Int.max), duration > .zero else { throw ProjectFailure("Add content to the project before exporting chapters.") }
		var lines: [String] = []
		for (index, chapter) in chapters.enumerated() {
			guard chapter.time.time.isNumeric, chapter.time.time >= .zero, chapter.time.time < duration else { throw ProjectFailure("Move each chapter within the project before exporting.") }
			let seconds = Int(chapter.time.seconds.rounded(.down))
			let end = index + 1 < chapters.count ? chapters[index + 1].time.seconds.rounded(.down) : duration.seconds
			guard end - Double(seconds) >= 10 else { throw ProjectFailure("Leave at least 10 seconds between chapters and between the last chapter and the project end.") }
			let title = chapter.title.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
			guard !title.isEmpty else { throw ProjectFailure("Give each chapter a title before exporting.") }
			let stamp = seconds >= 3600 ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) : String(format: "%02d:%02d", seconds / 60, seconds % 60)
			lines.append(stamp + " " + title)
		}
		return lines.joined(separator: "\n") + "\n"
	}
}

struct ProjectMarkerSheet: View {
	@State var marker: ProjectMarker
	let save: (ProjectMarker) throws -> Void
	@Environment(\.dismiss) private var dismiss
	@FocusState private var typing: Bool
	@State private var error: String?

	var body: some View {
		NavigationStack {
			Form {
				TextField("", text: $marker.title).editorFieldLabel("Name").focused($typing).submitLabel(.done).onSubmit { typing = false }
				Picker("Type", selection: $marker.kind) { ForEach(ProjectMarkerKind.allCases) { Text($0.rawValue).tag($0) } }
				Button("Save") {
					do {
						marker.title = marker.title.trimmingCharacters(in: .whitespacesAndNewlines)
						guard !marker.title.isEmpty else { throw ProjectFailure("Enter a name for the marker.") }
						try save(marker)
						dismiss()
					} catch { self.error = error.localizedDescription }
				}
			}
			.dismissKeyboardToolbar(while: typing) { typing = false }
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
				ToolbarItem(placement: .principal) { Text("Edit Marker").accessibilityAddTraits(.isHeader) }
			}
			.navigationBarTitleDisplayMode(.inline)
			.alert("Could Not Save Marker", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} } message: { Text(error ?? "") }
			.task { typing = true }
		}.editorAppearance()
	}
}

struct ChapterExportSheet: View {
	let project: EditingProject
	@Environment(\.dismiss) private var dismiss
	@State private var name = ""
	@State private var file: ExportFile?
	@State private var error: String?
	@FocusState private var typing: Bool
	@AccessibilityFocusState private var exportFocused: Bool
	var body: some View {
		NavigationStack {
			Form {
				TextField("", text: $name).editorFieldLabel("Filename").focused($typing).submitLabel(.done).onSubmit { typing = false }
				Button("Export YouTube Chapters") {
					typing = false
					do {
						guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ProjectFailure("Enter a filename.") }
						let text = try ChapterFileCodec.encode(project.markers ?? [], duration: project.duration)
						let output = try ExportFile(name: name, suffix: "txt")
						try text.write(to: output.url, atomically: true, encoding: .utf8)
						file = output
					} catch { self.error = error.localizedDescription }
				}.accessibilityFocused($exportFocused)
			}
			.dismissKeyboardToolbar(while: typing) { typing = false }
			.toolbar {
				ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
				ToolbarItem(placement: .principal) { Text("YouTube Chapters").accessibilityAddTraits(.isHeader) }
			}
			.navigationBarTitleDisplayMode(.inline)
			.sheet(item: $file, onDismiss: { exportFocused = true }) { output in
				AudioFileShareSheet(file: output) { problem in if let problem { error = problem.localizedDescription } }
			}
			.alert("Could Not Export Chapters", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) { Button("OK") {} } message: { Text(error ?? "") }
			.onAppear { if name.isEmpty { name = project.name + "-chapters" } }
		}.editorAppearance()
	}
}
