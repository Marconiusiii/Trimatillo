import SwiftUI

struct HelpView: View {
	@Environment(\.dismiss) private var dismiss
	var body: some View {
		NavigationStack {
			List {
				Text("Start with Quick Start to edit your first clip, or choose a topic below.").editorTouchRow(alignment: .leading)
					.listRowBackground(EditorTheme.surface)
				ForEach(HelpTopic.allCases, id: \.self) { topic in
					NavigationLink(value: topic) { Text(topic.rawValue).editorTouchRow(alignment: .leading) }
						.listRowBackground(EditorTheme.surface)
				}
			}
			.editorListMargins()
			.scrollContentBackground(.hidden)
			.background(EditorTheme.workspace)
			.navigationTitle("Trimatillo Help")
			.toolbar {
				ToolbarItem(placement: .topBarLeading) { Button("Done") { dismiss() } }
			}
			.navigationDestination(for: HelpTopic.self) { topic in
				List {
					Text(topic.introduction).editorTouchRow(alignment: .leading).listRowBackground(EditorTheme.surface)
					if topic == .projects || topic == .captioner || topic == .describer || topic == .voicer {
						NavigationLink(value: HelpTopic.touch) {
							Text(HelpTopic.touch.rawValue).editorTouchRow(alignment: .leading)
						}
						.listRowBackground(EditorTheme.surface)
					}
					ForEach(topic.sections, id: \.title) { section in
						Section {
							ForEach(section.rows.indices, id: \.self) { index in
								let step = section.numbered ? "\(index + 1). " : ""
								Text(step + section.rows[index]).editorTouchRow(alignment: .leading)
							}
						} header: { Text(section.title).editorTouchRow(alignment: .leading).accessibilityAddTraits(.isHeader) }
						.listRowBackground(EditorTheme.surface)
					}
				}
				.editorListMargins()
				.scrollContentBackground(.hidden)
				.background(EditorTheme.workspace)
				.navigationTitle(topic.rawValue)
				.navigationBarTitleDisplayMode(.inline)
			}
		}
	}
}

private struct HelpSection {
	let title: String
	let numbered: Bool
	let rows: [String]

	init(_ title: String, numbered: Bool = false, _ rows: [String]) {
		self.title = title
		self.numbered = numbered
		self.rows = rows
	}
}

private enum HelpTopic: String, CaseIterable {
	case first = "Quick Start"
	case touch = "Direct Touch Editing"
	case menus = "Menus and selections"
	case actions = "VoiceOver actions"
	case keys = "Keyboard commands"
	case open = "Open a clip"
	case playback = "Playback and the playhead"
	case cuts = "Markers, trims, and joins"
	case save = "Save and export"
	case projects = "Multitrack projects"
	case captioner = "Captioner"
	case describer = "Describer"
	case voicer = "Voicer"
	case mixer = "Mixer"
	case generators = "Generators and compositing"

	var introduction: String {
		switch self {
		case .menus: "Use selection menus to change a value and action menus to run a command."
		case .generators: "Create text, backgrounds, and silence, then arrange visual layers over your video."
		case .mixer: "Adjust volume and stereo position for project tracks and individual audio clips."
		case .voicer: "Record a voice-over take and place it at a chosen time in your project."
		case .describer: "Describe what happens in a passage with a timed transcript, a spoken recording, or both."
		case .captioner: "Write timed text for dialogue, music, and sounds as you play through your project."
		case .projects: "Arrange video and audio clips on a shared timeline. Each placement has its own edits."
		case .first: "Trim the beginning and end of a clip, then cut a passage from the middle and save a copy."
		case .open: "Open an audio or video file in Trimatillo, or send a video from Photos to the Cutting Board."
		case .playback: "The playhead is your current position in the clip. Move it to find the moment you want to edit."
		case .cuts: "A trim shortens one end of a clip. Cutting a passage from the middle creates a join where the two remaining sections meet."
		case .actions: "Use the VoiceOver Actions rotor to step through a clip, go to markers, and redo edits."
		case .touch: "Choose Direct Touch Editor in the Cutting Board, or Direct Touch in Editor, Captioner, Describer, or Voicer. It opens at the current playhead. Use the common gestures below and the additional gestures for that workspace."
		case .keys: "Use a connected keyboard to control playback, edit clips, and add generators and transitions in Editor."
		case .save: "Save an edited clip from the Cutting Board or export a project timeline from Project Actions."
		}
	}

	private static var projectExport: HelpSection {
		HelpSection("Export a project", numbered: true, [
			"Open Project Actions beside the project name and choose Export. Export includes the full timeline and its track volumes.",
			"To make captions part of the picture, turn on Burn In Open Captions. The movie uses the captions and timing in the Caption Timeline.",
			"For video, choose Export to Photo Library to save a new video to the library, or Export to Files to choose a folder. For an audio project, choose Export to Files. Stereo exports use M4A; spatial exports use MOV.",
			"In Files, choose a folder and filename for the export.",
			"HDR video is exported in HDR when supported by the device and media format.",
			"On iOS 26 or later, supported spatial recordings retain spatial audio in project exports, alongside a stereo version for playback. Track volume, fades, and Audio Description ducking apply across the original soundfield. Added recordings and music play in front. If the source layout or applied audio effects require conversion, choose Export in Stereo to create a two-channel mix."
		])
	}

	var sections: [HelpSection] {
		switch self {
		case .menus: [HelpSection("Choose a value", numbered: true, [
			"Open a selection control, such as Resolution, Microphone, Channel Routing, or Transition. Its current value appears beside the control name and has a checkmark in the menu.",
			"Choose an option to change the value. Dismiss the menu without choosing an option to keep the current value."
		]), HelpSection("Run an action", numbered: true, [
			"Open an action menu, such as Project Actions, Edit Actions, Import Media, or a timeline clip. Choose the command you want to run.",
			"For a saved project or a transition, tap to open it. Touch and hold to show its menu. With VoiceOver, these commands are also available through the Actions rotor.",
			"Dismiss a menu without choosing a command to return to its control. A command may open another screen, change the project, or request confirmation."
		])]

		case .generators:
			[HelpSection("Create a clip", numbered: true, [
				"Choose the destination track with Timeline Chooser. In Project Direct Touch, swipe right with four fingers to open Add Generator. In Editor, use the track's Add Generator accessibility action, press G, or choose Generators.",
				"On a video track, choose Text, Black, Solid Color, or Gradient. On an audio track, create Silence. Duration in Seconds starts at five seconds, or uses the marked range when valid In and Out points are set.",
				"For text, choose a preset and enter Text. Title and Subheading adds a second line; Name and Role adds a role below the name. Subtitle creates a text clip that appears over the video.",
				"Open Typography to change font, bold, Font Size in points, or line spacing. Layout controls text position, safe margin, and width.",
				"Choose Append, Insert at Playhead, Overwrite at Playhead, or New Track at Playhead. Enter a track name when creating a new track. Choose Preview to play the result in the project before adding it.",
				"Enable Shift Other Tracks to move later clips, captions, and descriptions on other tracks by the generator's duration. Entries beginning before the placement time stay where they are. Leave it off to change only the destination track and its linked audio."
			]), HelpSection("Choose generator options", numbered: true, [
				"Open the menu beside Generator, Preset, Font, Placement, or Direction. The checkmark identifies the current choice.",
				"Choose an option to update the control, or dismiss the menu to keep the current choice. Text Position, Position, Blend Mode, and Sizing use the same selection menus.",
				"Choose Add to place the generator and return to the Editor. VoiceOver announces the generator type followed by added when the save succeeds.",
				"For a color, open its color control, then open Preset Color and choose a color. Choose Done to apply it or Cancel to return without applying it."
			]), HelpSection("Add photos and graphics", numbered: true, [
				"Choose Import Media in Project Media, then select a photo from Photo Library or a JPEG, PNG, or HEIF image from Files.",
				"Open Cutting Board from the source image's accessibility actions or menu. The Image Cutting Board shows a preview and controls for creating a timed video clip. Set Duration in Seconds; it starts at five seconds, or uses the project's marked In and Out range at import.",
				"If the project has no video settings yet, choose its Resolution and Frames per Second in Project Video Settings, then select Use Settings.",
				"Open Sizing and choose Fit to show the whole image, Fill to cover the project frame, or Original Size to use the image's pixel dimensions. The picker displays the selected method. Parts outside the frame are cropped.",
				"Choose Center, an edge, or a corner with Position. Scale resizes the image around its center. Horizontal Offset and Vertical Offset move it across the frame. Transparent margins count as part of the image.",
				"Leave Transparent Background on to layer the image over footage. Turn it off and choose Background Color to fill the frame behind the image, including transparent areas. Opacity adjusts the whole image clip; Blend Mode combines it with the tracks below.",
				"Adjust Scale from 0% to 400%. 100% keeps the size established by Fit, Fill, or Original Size. Smaller values shrink the image toward its center; 0% makes it invisible. Scaling keeps the center in place and recalculates the offsets.",
				"Rotation turns the image around its center from -180 to 180 degrees. Positive values turn clockwise; negative values turn counterclockwise. Flip Horizontally mirrors the image from left to right.",
				"Adjust offsets from the selected Position. Negative horizontal values move left; positive values move right. Negative vertical values move up; positive values move down. 0% keeps the selected position. At -100% or 100%, the image is fully offscreen. Values beyond those move it farther. The offset sliders range from -200% to 200%.",
				"Opacity ranges from 0% for transparent to 100% for fully opaque.",
				"With VoiceOver, swipe up or down on Scale, either offset, or Opacity to adjust by 10 percentage points. Double-tap and hold, then drag for single-percentage adjustments. Rotation uses the same gestures in degrees.",
				"Reset Values restores Fit, Center, 100% Scale and Opacity, zero Rotation and offsets, Normal blending, and a transparent background. It turns off Flip Horizontally and resets Background Color to black. Duration stays unchanged.",
				"Choose Preview in Project to play the image over the project at the playhead and check its position, transparency, and blend mode.",
				"Choose Append to create the image clip at the end of the current video track. Use Add at Playhead to insert, overwrite, or add it to a new video track. Each added clip keeps its own duration and appearance. The status beside the placement controls shows the destination and number of additions during this visit."
			]), HelpSection("Edit an image clip", numbered: true, [
				"Open a timeline image clip's Video Cutting Board to play and trim it. Choose Image Settings in Edit Actions to change its duration, background, sizing, or position.",
				"Apply fades and transitions from Timeline Clips or the Editor's Transitions menu. An image remains visible through the transition's extra frames."
			]), HelpSection("Set generator colors", numbered: true, [
				"Choose a preset color, or enable Custom Color and enter Red, Green, and Blue values from 0 to 255."
			]), HelpSection("Edit a generated clip", numbered: true, [
				"Open a generated timeline clip's accessibility actions or menu and choose Edit Generator. Change its text or appearance. Other copies retain their own settings.",
				"Edit Generator in Project Media changes the source settings for copies that have not received their own generator edits. Use the Cutting Board to trim a generated clip and Save Changes to update it on the timeline."
			]), HelpSection("Blend modes", [
				"Normal places the image over the tracks below. Use it for photos, titles, and logos; transparent areas reveal the underlying footage.",
				"Multiply darkens the underlying footage with the image's colors. White leaves the footage unchanged, and black makes it black. Use it for shadows or dark textures.",
				"Screen lightens the underlying footage. Black leaves it unchanged, and white makes it white. Use it for light or smoke effects with a black background.",
				"Overlay darkens dark areas and lightens light areas in the underlying footage, increasing contrast. Use it to blend a texture into footage.",
				"Add combines the brightness of both layers, creating a stronger lightening effect. Use it for glows or light effects; bright areas can become white.",
				"Subtract removes the image's color values from the underlying footage, darkening it and potentially changing its colors. Black leaves the footage unchanged. Use it for darkening or contrasting color effects."
			]), HelpSection("Layer clips", numbered: true, [
				"Place the title or other visual clip on a video track above the footage. Open the timeline clip in the Cutting Board, then choose Edit Actions and Compositing.",
				"Opacity controls how much of the clip is visible. Blend Mode combines its colors with the tracks below. Scale changes the clip size; Position and the horizontal and vertical offsets place it within the project frame.",
				"Open the Position or Blend Mode picker and choose a value. The picker displays the selection and applies it to the clip.",
				"Choose Preview to play the project with these settings. Compositing applies to this timeline clip. Reset Compositing restores full opacity, normal blending, original size, and centered position.",
				"For transparent titles, enable Transparent Background in Edit Generator. Background colors and text panels remain editable there. Project export includes the generated clips and their compositing settings."
			])]
		case .mixer:
			[HelpSection("Mix an audio clip", numbered: true, [
				"Open an audio file on its own, or choose Open Audio Cutting Board from an audio timeline clip. This includes the sound linked to a video clip. Choose Mixer below the playback controls. Saving keeps linked audio and video timing together.",
				"Use Play or Magic Tap to listen while adjusting Volume, Pan, Balance, Stereo Width, Channel Routing, or Master Volume. Mute silences the clip. Reset Mix restores the defaults.",
				"Pan moves the sound left or right. Balance lowers one side of a stereo recording. Stereo Width narrows the sound toward mono or widens its separation. Channel Routing uses both channels, copies either channel to both sides, or swaps left and right.",
				"For a timeline clip, choose Save Changes in the Cutting Board to keep its mix. Append and Add at Playhead also include the current mix. Each clip keeps its own settings; the track mixer adjusts their combined output.",
				"For a standalone clip, export the edited audio to include its mix. Undo and Redo in the Cutting Board restore mixer changes."
			]), HelpSection("Mix voice and project audio", numbered: true, [
				"Press Command-Shift-M or open Mixer. Set In and Out around a passage with voice and background sound. Turn on Loop and press Play to repeat it.",
				"Press Command-Option-Up Arrow or Command-Option-Down Arrow to switch tracks, or choose a track in Timeline Chooser.",
				"Turn on Mute to silence the selected track in the project and its export. Turn on Solo to listen to the selected track alone, or solo several tracks to hear them together. Leaving Mixer clears Solo.",
				"To match clips recorded at different levels, open Track Effects from the audio track heading in Editor. Choose Effects, then Match Loudness. Use Mixer Volume to adjust the matched track as a whole.",
				"Adjust Volume while listening to balance the selected track with the rest of the project.",
				"Adjust Pan to move the track left or right. Stereo Balance lowers the opposite channel. Center gives both channels their original position and balance.",
				"Adjust Stereo Width to narrow or widen the sound. Choose Mono to bring both sides together or Original for the recorded width.",
				"Use Channel Routing to keep both channels, send the left or right input to both sides, or swap left and right.",
				"Adjust Master Volume to change the level of the whole mix. Reset Track Mix restores the original volume, stereo position, width, and routing, and clears Mute and Solo. Choose Undo to reverse a saved mix adjustment.",
				"Choose Export in Project Actions to include your volume, stereo, mute, and audio ducking settings. Solo applies only while listening in Mixer."
			])]
		case .voicer:
			[HelpSection("Record a take", numbered: true, [
				"Open Voicer and move the project playhead to the start of the narration.",
				"Press Command-Shift-V from the project, or choose Record Voice Over. To use a different insertion time, change Insert at Time or Insert at Frame.",
				"Enter a Clip Name. Leave Source Audio Playback on to hear the project during the take, or turn it off to record with the project audio muted. Choose Record and speak after the rising cue. Choose Stop Recording when you finish.",
				"Choose Play Take to hear your recording alone, or Play with Primary Audio to hear it at the insertion time. Choose Record again to make another take. Recover Take opens a saved draft.",
				"Choose Add to Project. The take appears on a Voice Over audio track. Takes that overlap use separate tracks. Project export includes the recording.",
				"Open the take in the Voice Over timeline. Choose Open Cutting Board, trim the take, then choose Save Changes. Choose Move to Time to change its start.",
				"Remove from Track removes this placement. Delete from Project removes the recording and all timeline clips that use it. Choose Undo to restore the edit."
			])]
		case .describer:
			[HelpSection("Describe a passage", numbered: true, [
				"Open Describer in a project. Mark In at the beginning of the passage and Out at its end.",
				"For a written entry, select Descriptive Transcript in Timeline Chooser. Press Command-Shift-D or choose New Description. Enter the passage in Description Text.",
				"Choose Play In to Out to repeat the passage while writing or preparing a recording.",
				"For narration, select Audio Description in Timeline Chooser and choose New Description. In Audio Description, you can change Recording Name. Turn off Source Audio Playback to mute the passage during recording. Voicer and Audio Description share this setting. Choose Record. Allow microphone access when prompted. Speak after the rising cue. The project plays to Out. Choose Stop Recording when you finish speaking.",
				"Choose Play Take to hear the original recording. Speed Up to Fit trims silence from the end of the take. Your voice plays at its recorded speed if it fits before Out. Longer narration speeds up and keeps its pitch. Choose Trim at Out to play the original take up to Out. Play with Primary Audio previews the result against the passage.",
				"To resume a recorded draft, mark the passage, open Audio Description, and choose Recover Take."
			]), HelpSection("Review and export", numbered: true, [
				"Use Timeline Chooser to switch between Descriptive Transcript and Audio Description at the current playhead. Projects open with Audio Description selected when recordings exist, or Descriptive Transcript when only written entries exist.",
				"For a group, use Select Clip in each entry's accessibility actions or menu, then choose Shift Clips on a selected entry. To shift the whole timeline, choose Shift Track from its heading. Choose Earlier or Later and enter Seconds. Recording lengths and spacing stay the same; Undo reverses the shift.",
				"Open an entry's accessibility actions or menu to go to its start, edit, or delete it. Return edits a focused entry with a keyboard. Mark a new range and choose Use Marked Range while editing to change its timing. Undo restores a deleted entry.",
				"A transcript spans the marked range. A shorter recording ends when the take ends. Entries on the two timelines can be changed independently.",
				"On the Audio Description timeline, choose Audio Ducking to lower project audio during descriptions. Set how much to lower the audio and how gradually it fades. Project playback and movie export use the same mix.",
				"On the Descriptive Transcript timeline, choose Export Description Transcript to share the timed text as a WebVTT file. To export the movie with narration, choose Project Actions, then Export.",
				"Open Audio in the main Settings sheet to select a microphone or audio output. Same as System uses the microphone selected by your device."
			])]
		case .captioner:
			[HelpSection("Captioner keyboard commands", [
				"Press I and O to mark In and Out without stopping playback. Option-I and Option-O clear the markers.",
				"Press Command-Shift-C to open New Caption. Return edits the focused caption or the caption at the playhead.",
				"Press Space or K to play or pause. J rewinds and L plays forward.",
				"Press Left or Right Arrow to step one frame. Hold Shift to step ten frames.",
				"Press semicolon or apostrophe for the previous or next caption point. Command-Left Arrow and Command-Right Arrow also navigate points.",
				"Home or Command-Up Arrow goes to Start. End or Command-Down Arrow goes to End. T reads the playhead.",
				"Command-Z undoes a project change. Command-Shift-Z redoes it."
			]), HelpSection("Create a caption", numbered: true, [
				"Open a project and choose the Captioner tab. The playhead stays at the same position when you switch tabs.",
				"Move to the beginning of the passage and choose Mark In. Move to its end and choose Mark Out.",
				"Choose New Caption and enter the caption text. Play Selection repeats the marked passage while you write.",
				"Use Insert Caption Description to add a music description, sound description, or lyrics. Replace the sample words with your own.",
				"The caption appears in the Caption Timeline and over the picture during its marked range."
			]), HelpSection("Review and export", numbered: true, [
				"Open a caption's accessibility actions or menu to go to its start, edit it, or delete it. To change its timing, mark a new range, edit the caption, and choose Use Marked Range.",
				"Choose Finalize Captions to divide draft passages into captions of up to two lines. Timing gives each caption time to be read within the available passage.",
				"If passages need review, read the reason for each one. Shorten the text or adjust the marked range and finalize again. Undo restores the previous captions.",
				"Choose Export Captions, then SRT or WebVTT for timed captions, or Plain Text Transcript for the words in timeline order. Choose an app in the share sheet or choose Save to Files."
			])]
		case .projects:
			[HelpSection("VoiceOver actions", [
				"Use a clip's accessibility actions to open its Cutting Board, move it, or remove it. Use track headings to reach Track Actions."
			]), HelpSection("Project keyboard commands", [
				"On a project Cutting Board, E appends, Option-W opens Add at Playhead, W inserts and splits, and D overwrites. Command-U saves changes to an existing placement.",
				"In Editor, G opens Add Generator for the selected video or audio track.",
				"X applies Cross Dissolve on a video track or Cross Fade on an audio track at the edit point.",
				"F opens Quick Fade at the playhead on the selected track.",
				"Command-T opens Transitions at the playhead on the selected video or audio track.",
				"In Editor, M adds a marker and Option-M adds a chapter at the playhead.",
				"From Editor, Command-Shift-C opens New Caption using the In and Out markers. Command-Shift-D opens New Description, and Command-Shift-V opens Record Voice Over.",
				"On the project timeline, Space or K plays or pauses, including when a clip is focused. K also stops rewind or fast forward. J rewinds and L plays forward. Left and Right Arrow step one frame, or ten with Shift. T reads the playhead. Home and End jump to the project boundaries.",
				"I and O mark In and Out at the current playhead without stopping playback. Hold Option to clear a marker. Semicolon and Apostrophe move to the previous and next boundary or marker. Command-Left and Command-Right do the same.",
				"Command-Option-Up and Command-Option-Down select a track. C or Return opens the focused clip, or the clip at or after the playhead when no clip is focused. Command-B splits at the playhead. Command-[ and Command-] trim the start and end.",
				"On a caption or description timeline, C or Return edits the focused entry or the entry at the playhead. S selects an entry, and Delete removes the selected entries.",
				"A timeline clip's menu and VoiceOver actions begin with its Cutting Board, Select Clip or Deselect Clip, and drag commands. Movement and editing commands follow, with removal and deletion last. Source images offer Open Image Cutting Board; timed images on a video track offer Open Video Cutting Board.",
				"S selects or deselects a clip. With a clip focused, Shift-S starts a drag or adds the clip to the current drag. Use Left or Right Arrow to choose a destination and Command-Option-V to drop. Escape cancels. Without a selected destination, Command-Option-V drops after the focused clip.",
				"Command-Option-Left and Command-Option-Right move a clip or selected group earlier or later. Delete removes the selected clips. Command-Z undoes and Command-Shift-Z redoes."
			]), HelpSection("Create a project", numbered: true, [
				"Choose Create Project and enter a name.",
				"Choose Same as Media to use the size and frame rate of the first video you place on the timeline. To set your own, choose a resolution and enter a frame rate.",
				"Choose Custom to enter a width and height. With Lock Aspect Ratio on, changing one dimension adjusts the other.",
				"To set a length to aim for, turn on Use Set Project Duration and enter the Duration in Seconds. Clips can extend beyond that duration."
			]), HelpSection("Mix landscape and portrait video", numbered: true, [
				"Import the videos into Project Media. Open the first video in the Cutting Board, make your edits, and choose Append for the destination video track.",
				"Open each additional video and append it to that same track. Different resolutions and orientations can share the track. With Magnetic on, edits keep later clips together on that track.",
				"The project keeps its chosen resolution and frame rate. With Same as Media, the first video placed on the timeline sets them. Each video is rotated upright and fitted proportionally inside the project frame, with space beside or above it when the proportions differ.",
				"Play across the joins to review the sequence. Export uses the project frame for the combined video."
			]), HelpSection("Help and app settings", [
				"From any project tab, open Project Actions and choose Help or Trimatillo Settings. Trimatillo Settings changes app-wide preferences, including appearance, timecode, and Direct Touch scrubbing."
			]), HelpSection("Change app preferences", numbered: true, [
				"Open Trimatillo Settings. Choose Appearance or Control Color to change how the interface looks, or Timecode or Direct Touch Scrubbing to change editing preferences.",
				"Open the menu beside the setting name and choose a value. A checkmark identifies the current choice. Choosing a value updates the setting and saves your preference.",
				"Dismiss the menu without choosing a value to keep the current setting."
			]), HelpSection("Mute while scrubbing", numbered: true, [
				"Open Trimatillo Settings and find Editing.",
				"Turn on Mute While Scrubbing to move through the Cutting Board or project timeline without scrub audio. The playhead and video preview continue to update.",
				"Turn it off to hear scrub audio again. Normal playback and exported audio are unchanged."
			]), HelpSection("Change project settings", numbered: true, [
				"Open Project Actions beside the project name and choose Project Settings.",
				"Edit the name, resolution, frame rate, or duration. Resolution and frame rate apply to project playback and export."
			]), HelpSection("Arrange clips", numbered: true, [
				"Expand the Project Media heading. Choose Import Media above the source list. Choose Photo Library for photos, Video Library for videos, or Files for images, video, and audio.",
				"Select images or video clips in the order you want to import them. Choose Preview Image or Preview Images in Photo Library, or Preview Clip or Preview Clips in Video Library.",
				"With VoiceOver, adjust the Image Preview or Clip Preview page control to move between your selections. You can also swipe horizontally between pages. Magic Tap plays or pauses the current video. Changing pages pauses playback.",
				"Turn off Include Image or Include Clip to leave the current item out of the import. Choose Use Image or Use Images for photos, or Use Clip or Use Clips for videos, to add the included items to Project Media. VoiceOver focus moves to the first imported item.",
				"Choose Open Cutting Board from the source clip's accessibility actions or menu. Trim the clip or cut a marked range.",
				"Choose Append to add the marked portion after the last clip on the selected compatible track. With fewer than two markers, Append uses the entire current edit. The status beside the placement controls shows the completed action, destination track, and number of additions during this visit. Keep the Cutting Board open to append another passage.",
				"Primary Audio Track includes the linked sound from Primary Video. The linked clip follows the video through trims, splits, moves, and removal. Use Track Effects on Primary Audio Track to adjust its volume.",
				"Choose a timeline clip to jump to its start or end, remove it, or reopen its Cutting Board. Choose Save Changes to update that placement. Closing the Cutting Board returns VoiceOver to the clip you opened.",
				"Use the Undo menu to undo or redo a project change."
			]), HelpSection("Preview and apply track effects", numbered: true, [
				"Open the track heading in Editor and choose Track Effects. Move the playhead to the passage you want to hear and choose Play. Magic Tap also plays or pauses the preview.",
				"On an audio track, open Effects and choose Match Loudness to bring clips recorded at different volumes to a common level. On Primary Audio Track, this includes sound from video clips.",
				"Set Playback Level to choose how loud the clips should sound. Higher values are louder. Peak Limit sets the highest peak allowed by Match Loudness. A clip with a strong peak may stay quieter.",
				"Choose Even Out Volume from Effects to soften louder passages within clips. Start Smoothing Above sets the level where smoothing begins. A higher Smoothing Strength reduces louder passages more.",
				"During playback, turn Bypass Effects on to hear the original levels and off to hear the effects. Adjust Volume to change the level of the whole track.",
				"Track effects apply to existing clips and clips added later. In Editor, choose Undo to reverse a saved effect change."
			]), HelpSection("Add and preview transitions", numbered: true, [
				"Move the playhead onto a clip or to the cut where two clips meet. Open the Transitions menu beside Generators to choose Add Transition..., Quick Fade, or Cross Dissolve or Cross Fade for the selected track. To work on a specific clip, use its accessibility actions or menu. The track heading also offers these commands.",
				"At a cut, choose a transition and its Duration in Seconds. Video choices include Cross Dissolve, Fade Out/Fade In through black, Fade Through White, directional wipes, slides, covers and reveals, circles, and Pixel Dissolve. Audio offers Cross Fade and Fade Out/Fade In.",
				"Use Easing with a wipe, slide, cover, reveal, or circle to change its movement over time. Linear keeps a steady pace. Ease In slows toward the incoming picture, Ease Out accelerates away from the outgoing picture, and Easy Ease smooths both ends.",
				"Turn on Crossfade Audio to include linked video sound. Choose Linear or Equal Power for the audio curve. Equal Power maintains more volume around the middle of a crossfade.",
				"Use Magic Tap or Play to preview. Playback loops around the transition. Adjust the settings to prepare an updated preview. Use the playhead to choose another position.",
				"If preview preparation fails, choose Retry Preview. If it fails again, close the transition screen and reopen the project.",
				"Reopen Transitions at the same cut to adjust it or choose Remove Transition. Undo and Redo restore saved transition changes.",
				"Choose Quick Fade to apply Fade In, Fade Out, or both, with separate durations. At a shared cut, Fade Out affects the outgoing clip and Fade In affects the incoming clip. From a selected clip's menu, both apply to that clip.",
				"Cross transitions use extra source material on both sides of the cut. If there is too little available, shorten the transition or adjust the cut in the Cutting Board. The project duration stays the same.",
				"Transitions follow their clips. Removing a clip, separating a joined pair, or shortening a clip beyond its transition removes the affected transition. Undo restores it.",
				"Applied fades and transitions appear beside their clips. Fade In appears before a clip, Fade Out after it, and a transition between clips before the incoming clip. Open an entry to adjust it or choose Remove Transition and save. Transitions that include linked audio also appear on its audio track; either entry edits the same transition.",
				"In Editor, press X for a quick crossfade, F for Quick Fade, or Command-T for Transitions. These commands use the playhead on the selected track. Commands in a clip's own menu apply to that clip."
			]), HelpSection("Project playback and navigation", [
				"Choose Rewind or Fast Forward to play in that direction. Repeat to select 1x, 1.5x, 2x, 4x, or 8x. Changing direction starts at 1x.",
				"Use the Go to Start accessibility action on Rewind or Go to End on Fast Forward to move to that boundary of the project.",
				"Press Space or K to play or pause, J to rewind, and L to play forward. Left and Right Arrow step one project frame. Hold Shift to step ten frames.",
				"Drag across Playhead to preview the project from start to end. Lift to leave the playhead there.",
				"With VoiceOver, focus Playhead, double-tap and hold until you hear three rising tones, then drag left or right. After lifting your finger, use Magic Tap to play or pause at the playhead. Swipe up or down to move five seconds forward or back. Short projects use smaller steps.",
				"When scrub audio is unavailable, VoiceOver reads the timecode after a brief pause in your drag or when you lift.",
				"Choose Jump to Time, between Mark In and Mark Out, to enter a time or frame in your selected timecode format.",
				"Choose Step Back or Step Forward to move one project frame. In the Actions rotor, choose the 10-frame action or the previous or next edit point. Double-tap to use that action again while the button stays focused.",
				"Previous Edit Point and Next Edit Point move between clip boundaries on the selected track, project markers, Start, and End. VoiceOver identifies the clip at a boundary and reads the position. Where two clips meet, it names the clip that begins there.",
				"Choose Mark In or Mark Out to set a marker. Its actions let you go to it or clear it. Pressing the marker button at its marked position also clears it. Opening a project clears its previous In and Out markers."
			]), HelpSection("Markers and chapters", numbered: true, [
				"Move the playhead to the position you want to mark. Open Markers and choose Add Marker or Add Chapter. With a keyboard, press M for a marker or Option-M for a chapter.",
				"Choose Markers in Timeline Chooser. Each entry shows its name, type, and time. Use its menu or VoiceOver actions to go to it, edit its name or type, move it to a time, shift it, or delete it.",
				"Use Select Marker to choose several entries, then Shift Markers or Delete Markers to act on the selection. Undo and Redo restore marker changes.",
				"To export chapters, add at least three Chapter entries. Start the first at 00:00 and leave at least 10 seconds for each chapter, including the last chapter before the project ends.",
				"Choose Export YouTube Chapters in Project Actions. Enter a filename and export the text file through the share sheet. Copy its timestamps and titles into your YouTube video description."
			]), HelpSection("Name project media", numbered: true, [
				"Expand Project Media. Open the source item's menu or actions and choose Rename Media.",
				"Media Name is ready to edit. Enter the name to use for the source and its timeline clips. Icons and spoken media types identify the content even after renaming it.",
				"Append a second passage from the same source. A clip named Interview becomes Interview A on the timeline, and the new passage is Interview B. Each clip keeps its letter when moved."
			]), HelpSection("Full Screen Preview", numbered: true, [
				"Pause or step to the picture you want to inspect. With VoiceOver, focus Video frame to explore the image.",
				"Choose Full Screen Preview beside Direct Touch to open the project at the playhead.",
				"Use Magic Tap or Play and Pause to control playback. Adjust the playback slider to move to another time."
			]), HelpSection("Add at Playhead", numbered: true, [
				"Set the project playhead to the destination time before opening the Cutting Board. Mark the source passage and choose Add at Playhead.",
				"Choose New Track and enter a name, or choose an existing destination track for Overwrite or Split.",
				"Overwrite replaces the covered time. The original resumes after the added clip. Split inserts the selection and moves later material on that track forward.",
				"When a named video track first receives a clip with audio included, its linked audio track appears. The sound follows the video through edits. Adjust its volume in Track Effects.",
				"For a video cutaway, choose New Track. Turn off Include Clip Audio to keep the underlying sound."
			]), HelpSection("Track actions and clip movement", numbered: true, [
				"In Editor, use Timeline Chooser to browse video and audio tracks, Voice Over tracks, Captions, Audio Description, and Descriptive Transcript. The order is Captions, additional video tracks, Primary Video, Primary Audio, additional audio tracks including Voice Over, Audio Description, and Descriptive Transcript. The selected timeline shows its clips or entries and their edit points. Open a media track heading for Track Actions, including Track Effects and Magnetic.",
				"Use Previous Edit Point and Next Edit Point to move between boundaries in the selected timeline. Caption and description boundaries identify their entries. Choose Go to Start or Go to End in an entry's accessibility actions or menu to move directly to it.",
				"Open caption and description entries from Editor to edit, select, shift, or delete them. Their specialized tabs also provide recording and creation tools. In Editor, Command-Option-Up Arrow and Command-Option-Down Arrow change timelines. Return opens the focused entry for editing.",
				"Choose Shift Track from the track heading's accessibility actions or menu to move all its clips by a set amount. For a group, select the clips and choose Shift Clips on a selected clip. Choose Earlier or Later and enter Seconds. Linked video and audio move together, spacing stays the same, and Undo reverses the whole shift.",
				"The primary tracks start with Magnetic on. Removing or trimming a clip shifts later clips on its track. New tracks use absolute placement. Turn Magnetic off to keep neighboring clips at their project times. Turning it on asks for confirmation when clips need to move together.",
				"Choose Move to Playhead on a clip to place its start at the playhead. On a magnetic track, a move into another clip splits it and preserves the rest. A move beyond the last clip appends it.",
				"Choose Remove from Track to remove one placement and keep its source in Project Media. To remove the source and every placement made from it, choose Delete from Project in the clip accessibility actions or menu, then confirm. Undo restores the source and its timeline clips together.",
				"Choose Move to Time, enter Start Time or Start Frame, then choose Move. Absolute placement needs open time for the clip. To leave a gap on a populated magnetic track, turn Magnetic off first.",
				"Choose Move to New Track, enter Track Name, and choose Move to keep the clip at its current time on a new track. Moving linked audio moves its video with it.",
				"On a clip, choose Select Clip to include it in a group. Choose Start Drag on a selected clip to pick up the group. Choose Add to Drag on another compatible clip to include it.",
				"Choose the destination track with Timeline Chooser. On the destination clip, choose Drop Before or Drop After followed by the destination clip name. On an empty compatible track, choose Drop on Track. After a drop, choose Undo or shake the device to restore the previous order. A group move takes one undo.",
				"You can also drag a clip onto the leading or trailing half of another clip to place it before or after that clip."
			]), HelpSection("Edit selected clips", numbered: true, [
				"Choose Select Clip in each clip's accessibility actions or menu. Selected clips form a group on that track. Choose Deselect Clip to remove a clip from the group.",
				"Choose Shift Clip to move one clip, or Shift Clips on a selected clip to move the group. Choose Earlier or Later, enter Seconds, then choose Shift.",
				"Choose Open Clips Cutting Board on a selected clip. The selected clips play consecutively for editing. Use the Cutting Board playback commands, markers, trimming, and Direct Touch gestures to edit the group. Command-U saves the changes. Closing returns VoiceOver to the clip that opened the board, or to the track heading if that clip was removed.",
				"Choose Quick Fade or Compositing from Effects to apply settings to the selected clips. Save Changes applies your edits to the project. Linked audio follows the video, and a magnetic track moves later clips to close the removed time.",
				"Choose Remove Clips from Track on a selected clip to remove the group. Undo restores the group together."
			]), Self.projectExport, HelpSection("Reopen and reconnect", numbered: true, [
				"Choose My Projects on the main screen, then the project name. Trimatillo saves each project change as you work.",
				"If a saved project cannot be read, restore its project file from backup. Choose another project in My Projects to keep editing.",
				"If a source is unavailable, open Project Media, choose the source, and reconnect it from Files or Photos. Choose the original to restore access for every placement.",
				"When moving to a new device, restore Trimatillo's project data from your device backup and make the original media available through Files or Photos. Trimatillo updates saved file references when it can locate a moved file. Reconnect unavailable clips in Project Media."
			]), HelpSection("Manage storage", numbered: true, [
				"From the main screen, open Settings, then Storage to check the space used by projects and temporary files.",
				"Choose Clear Temporary Files to remove unused working copies. Files in use are released when their import, edit, share, or export finishes.",
				"Choose Manage Projects to review each project's name and size, open it, or delete it.",
				"In the system Settings app, open Apps, then Trimatillo. Turn on Clear Temporary Files on Next Launch to request cleanup the next time Trimatillo is active."
			]), HelpSection("Delete a project", numbered: true, [
				"Open My Projects. On the project you want to remove, choose Delete Project from its accessibility actions or context menu.",
				"Check the project name and size in the alert, then choose Delete Project. This removes the edits and files saved inside that project. Original clips referenced from Photos or Files and exports saved elsewhere stay in their chosen locations."
			])]
		case .first:
			[HelpSection("Welcome screen animation", numbered: true, [
				"To show a still logo instead of the spinning tomato, open the Settings app and choose Accessibility, then Motion.",
				"Turn on Reduce Motion. Trimatillo shows the static logo on its welcome screen."
			]), HelpSection("Open a clip and trim its ends", numbered: true, [
				"Choose Trim a Clip. Choose Photo Library for a video or Files for an audio or video clip. Select your clip. For a Photo Library video, choose Use Clip in Clip Preview to open the Cutting Board.",
				"Choose Play. Pause where you want the clip to begin. Use Step Back or Step Forward to fine-tune the starting position.",
				"Open Edit Actions and choose Trim Head to Playhead. The clip now starts at the position you chose.",
				"Play or fast forward to where you want the clip to end. Pause and use the step buttons to refine the position.",
				"Open Edit Actions and choose Trim Tail to Playhead. The clip now ends at that position."
			]), HelpSection("Cut a passage from the middle", numbered: true, [
				"Rewind to the beginning of a passage you want to remove. Pause, refine the position with the step buttons, and choose Mark In.",
				"Play to the end of the passage. Pause and choose Mark Out.",
				"Open Edit Actions and choose Delete Marked Range. The playhead lands at the join where the remaining sections meet.",
				"Choose Export, then Save as New Clip. Choose a destination and save the edited copy."
			])]
		case .open:
			[HelpSection("From the welcome screen", [
				"Trim a Clip opens the source menu. Choose Photo Library for a video or Files for an audio or video clip.",
				"Use the picker's search field to find a clip. In Photo Library, select a video to open Clip Preview. When the preview is ready, use Magic Tap, Play, or the playback slider to check the video.",
				"Choose Use Clip to open the video in the Cutting Board.",
				"Choose Clip Info at the top of the board to read the clip's filename, duration, and available media details."
			]), HelpSection("From Photos", numbered: true, [
				"Select one video in Photos and choose Share.",
				"Choose Trimatillo from the apps row. Choose More to see the full list.",
				"Edit the shared video on the Video Cutting Board. Choose Export to save a copy."
			])]
		case .playback:
			[HelpSection("Move through a clip", [
				"With VoiceOver, focus Clip preview to use image description tools.",
				"In Settings, turn on Show Audio Waveforms to display the edited audio above Playhead in the Audio Cutting Board and in audio-only projects. The position line follows playback and movement of the Playhead slider.",
				"With VoiceOver, swipe up or down on Playhead to move five seconds forward or back. Short clips use smaller steps. Double-tap and hold, then drag to scrub. Magic Tap plays or pauses while Playhead is focused.",
				"Fast Forward plays forward. Rewind plays backward. Repeat either control to advance through 1x, 1.5x, 2x, 4x, and 8x. Switching direction starts at 1x.",
				"Use the Go to Start accessibility action on Rewind or Go to End on Fast Forward to move to that boundary of the edited clip.",
				"Press Space or K to play or pause, J to rewind, and L to play forward. Left and Right Arrow step one frame. Keyboard commands in Help lists all Cutting Board shortcuts.",
				"Drag the Playhead slider to scrub through the edited clip. Lift your finger to leave the playhead at that position. To scrub silently, turn on Mute While Scrubbing under Editing in Settings.",
				"Step Back and Step Forward move backward or forward one frame, using the clip's frame rate in the Cutting Board or the project's frame rate in Editor.",
				"Choose Jump to Time, enter seconds or a time separated by colons, then choose Jump.",
				"For frame entry, choose Frames under Timecode in Settings before opening the clip. On the Cutting Board, choose Jump to Time, enter a frame number, and choose Jump. Counting starts at zero."
			]), HelpSection("Full Screen Preview", numbered: true, [
				"Choose Full Screen Preview beside the playback controls to open the edited clip at the playhead.",
				"Use Magic Tap or Play and Pause to control playback. Adjust the playback slider to move to another time."
			])]
		case .cuts:
			[HelpSection("Select a range", [
				"Mark In sets the start of a selection at the playhead. Mark Out sets its end. Place Out after In.",
				"Move the playhead and set the same marker again to change its position.",
				"Edit Actions includes commands to clear each marker, play the marked range, and delete the selected passage."
			]), HelpSection("Trim and review", [
				"Trim Head to Playhead removes everything before the playhead. Trim Tail to Playhead removes everything after it.",
				"Previous Edit Point and Next Edit Point move among joins, markers, and the start and end of the clip.",
				"At a join, choose Adjust Edit Point in Edit Actions. Outgoing Out Point sets where the outgoing clip ends. Incoming In Point sets where the incoming clip begins.",
				"With VoiceOver focused on either point, swipe up to advance one source frame or down to go back one. The Out Point previews sound before the cut and the In Point previews sound after it.",
				"Activate either point to type a source time or frame number.",
				"Choose Undo to reverse a marker change, trim, deletion, or saved join adjustment. Repeat to undo earlier edits. To reapply an edit, choose Redo in Edit Actions.",
				"To undo by shaking your device, turn on Shake to Undo in Trimatillo Settings and in the device's Accessibility settings under Touch."
			]), HelpSection("Trim silences", numbered: true, [
				"Open Edit Actions and choose Trim Silences. With In and Out set, leave Only Between In and Out on to search that passage.",
				"Adjust the Silence threshold slider. A higher value includes louder sounds. Minimum silence sets the shortest pause to find. Retained silence sets how much of each pause to keep, divided between its two ends.",
				"Choose Find Pauses. If no pauses are found, adjust the detection settings and search again.",
				"For each pause, choose its numbered preview button to play that pause with up to half a second of the original clip on either side. Move the pause's Start or End slider to change the cut, or turn off Remove Pause to keep that passage.",
				"Time to remove shows the total duration of the selected cuts. Choose Preview Trimmed Clip to hear those cuts together.",
				"Choose Apply Cuts. Undo restores all the pauses from this operation in one step."
			])]
		case .actions:
			[HelpSection("Actions rotor", [
				"Focus Step Forward or Step Back. In the Actions rotor, swipe up or down to choose a ten-frame move or the next or previous edit point. Double-tap to perform the selected action.",
				"Focus Undo, select Redo in the Actions rotor, and double-tap to reapply the last edit you undid. Making a new edit clears the remaining redo history.",
				"Focus Rewind and choose Go to Start, or focus Fast Forward and choose Go to End.",
				"Focus a set In or Out marker and use its actions to jump to that time or clear the marker."
			])]
		case .touch:
			[HelpSection("Common gestures: one finger", [
				"Swipe right to step forward one clip or project frame.",
				"Swipe left to step back one clip or project frame.",
				"Double-tap and hold the second tap, then drag left or right to scrub with audio. Lift to leave the playhead there.",
				"Swipe down to mark In. Repeat at the marker to remove it, or at a new position to move it.",
				"Swipe up to mark Out. Repeat at the marker to remove it, or at a new position to move it.",
				"Triple-tap to close Direct Touch and return to the workspace."
			]), HelpSection("Common gestures: two fingers", [
				"Double-tap to play or pause. With VoiceOver, use Magic Tap.",
				"Swipe right to play forward. Repeat to increase speed through 1x, 1.5x, 2x, 4x, and 8x.",
				"Swipe left to rewind. Repeat to increase rewind speed through the same five speeds."
			]), HelpSection("Common gestures: three fingers", [
				"Tap once to hear the current playhead position.",
				"Swipe right to move to the next edit point or marker, including End.",
				"Swipe left to move to the previous edit point or marker, including Start.",
				"Swipe down to undo the last edit. Repeat to undo earlier edits. VoiceOver announces the action after each Undo.",
				"Swipe up to redo. Repeat to reapply edits in order."
			]), HelpSection("Scrubbing", [
				"In Settings, choose Direct Touch Scrubbing under Editing.",
				"Absolute is the default. The left edge is Start, the center is halfway through the edited clip or project, and the right edge is End. The playhead jumps to your finger when the hold begins.",
				"Relative starts each drag at the current playhead. For clips or projects ten seconds or longer, dragging from the center to either edge moves five seconds. For shorter content, the full width spans its duration.",
				"Lift and start another double-tap and hold to continue from the new playhead position. You can begin anywhere on the surface, including back at the center."
			]), HelpSection("Cutting Board: one finger", [
				"Double-tap at a join to adjust its boundaries."
			]), HelpSection("Cutting Board: two fingers", [
				"Swipe down to delete the marked range. When material remains on both sides, the sections meet at a join."
			]), HelpSection("Cutting Board: four fingers", [
				"Swipe right to trim the head of the clip to the playhead.",
				"Swipe left to trim the tail of the clip to the playhead.",
				"Swipe down in a project Cutting Board to append the marked portion to the timeline.",
				"Swipe up in a project Cutting Board to choose Append to Track, Add to New Track, Overwrite at Playhead, or Insert and Split at Playhead."
			]), HelpSection("Project Editor: one finger", [
				"Double-tap at a marker, caption, or description boundary to open that entry for editing."
			]), HelpSection("Project Editor: two fingers", [
				"Swipe up to select the previous project timeline and load its edit points.",
				"Swipe down to select the next project timeline and load its edit points."
			]), HelpSection("Project Editor: four fingers", [
				"Swipe left to open Markers, then choose Add Marker or Add Chapter at the playhead.",
				"Swipe right to open Add Generator for the selected track. Choose the generator and where to add it.",
				"Swipe down at an edit point to apply Cross Dissolve on a video track or Cross Fade on an audio track. The first duration is one second. Later uses follow the duration last saved for that transition.",
				"Swipe up to open Quick Fade at the playhead on the selected track. Set Fade In and Fade Out and their durations, then preview the result.",
				"Tap once to open Transitions for the clip or edit point on the selected track."
			]), HelpSection("Captioner: two fingers", [
				"Swipe down to open New Caption for the marked passage."
			]), HelpSection("Describer: one finger", [
				"Double-tap on an entry boundary to edit it. Double-tap elsewhere to create a description for the marked passage."
			]), HelpSection("Describer: two fingers", [
				"Swipe up to open Written Description for the marked passage. Description Text is ready to type.",
				"Swipe down to open Audio Description for the marked passage. Choose Record to start a take. Saving returns to Direct Touch Editor."
			]), HelpSection("Voicer: two fingers", [
				"Swipe down to open Record Voice Over at the playhead."
			]), HelpSection("Edit points by workspace", [
				"The Cutting Board stops at joins. Project Editor uses the selected timeline, including video, audio, Voice Over, Captions, Audio Description, and Descriptive Transcript.",
				"Captioner uses caption starts. Describer uses entry boundaries on its selected timeline. Voicer uses voice-over edit points.",
				"Project Editor opens on the selected track. Switching tracks keeps the playhead in place. Playback and scrubbing include the full project mix.",
				"At a shared project cut, the edit point uses the name of the clip beginning there in either direction."
			])]
		case .keys:
			[HelpSection("On the primary Cutting Board", [
				"Space or K plays or pauses. Press K during rewind or fast forward to stop at the current playhead.",
				"Use these commands anywhere on the primary Cutting Board. When a text field is active, type into the field; dismiss the keyboard to resume editing commands.",
				"Press J to rewind. Press it again to increase the speed.",
				"Press L to play forward. Press it again to increase the speed.",
				"Left Arrow or Right Arrow steps back or forward one frame. Hold Shift to move ten frames.",
				"T announces the current time."
			]), HelpSection("Navigate and edit", [
				"Home or Command-Up Arrow moves to the start.",
				"End or Command-Down Arrow moves to the end.",
				"Semicolon or Command-Left Arrow moves to the previous edit point.",
				"Apostrophe or Command-Right Arrow moves to the next edit point.",
				"I marks In. Option-I clears In.",
				"O marks Out. Option-O clears Out.",
				"Delete or Forward Delete removes the marked range.",
				"Command-Left Bracket trims the head to the playhead.",
				"Command-Right Bracket trims the tail to the playhead.",
				"Return at a join opens Adjust Edit Point.",
				"Command-Z undoes the last edit. Command-Shift-Z redoes it."
			]), HelpSection("Generators and transitions in Editor", [
				"Choose a track with Timeline Chooser and move the playhead to where you want to work. These commands use the selected track and playhead.",
				"G opens Add Generator.",
				"X applies Cross Dissolve on a video track or Cross Fade on an audio track at an edit point.",
				"F opens Quick Fade.",
				"Command-T opens Transitions."
			])]
		case .save:
			[HelpSection("Export a waveform image", numbered: true, [
				"Open an audio clip in the Audio Cutting Board. To export a passage, mark In and Out around it. With neither point set, the export uses the entire edited clip.",
				"Choose Edit Actions, then Export Waveform Image. Enter a filename and choose SVG for editable vector artwork or PNG for a raster image.",
				"Choose 60 sample positions for more detail or 50 for wider spacing. Fit to Page expands the loudest peak to the available height. Use Audio Levels keeps the height proportional to the audio level, including the clip's mixer settings.",
				"Choose Export to share or save the image. Both formats use an 11 by 8.5 inch landscape page with a half-inch margin and space below the waveform for a braille label. PNG exports at 300 dots per inch. SVG contains named sample lines that can be edited individually."
			]), Self.projectExport, HelpSection("Export from the Cutting Board", [
				"Save Changes to Original updates the selected Photos video or replaces a writable MOV, MP4, or M4A original in Files.",
				"Save as New Clip creates a separate clip. For video, choose Export to Photo Library or Export to Files. For audio, use the Files picker.",
				"In Files, choose a folder and filename for the edited clip.",
				"The Cutting Board preserves HDR and supported original audio layouts. On iOS 26 or later, supported spatial recordings can also retain spatial audio after sections are removed. If preservation is unavailable, Export in Stereo creates a two-channel version.",
				"When editing from the Photos Share sheet, choose Export, then Export to Photo Library or Export to Files under Save as New Clip.",
				"Export edits you want to keep before closing a clip in Trim a Clip."
			])]
		}
	}
}
