import AVFoundation

// These are playback assembly tracks, not user-visible timeline tracks.
// Reuse only a compatible track owned by this logical timeline, with no
// overlapping media. Transitions continue to receive independent tracks.
nonisolated enum ProjectVideoTracks {
	static func reusableTrack(for input: AVAssetTrack, in composition: AVMutableComposition,
		ownedTracks: [AVMutableCompositionTrack], at start: CMTime) -> AVMutableCompositionTrack? {
		guard let candidate = composition.mutableTrack(compatibleWith: input),
			ownedTracks.contains(where: { $0 === candidate }),
			candidate.timeRange.end <= start else { return nil }
		return candidate
	}
}
