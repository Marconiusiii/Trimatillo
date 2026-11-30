import AVFoundation

nonisolated enum TrackChannelRouting: String, Codable, CaseIterable, Identifiable, Sendable {
	case both, left, right, swap
	var id: Self { self }
	var title: String {
		switch self {
		case .both: "Both Channels"
		case .left: "Left Channel Only"
		case .right: "Right Channel Only"
		case .swap: "Swap Left and Right"
		}
	}
}

nonisolated struct TrackStereoMix: Codable, Hashable, Sendable {
	var pan: Double = 0
	var balance: Double = 0
	var width: Double = 1
	var routing: TrackChannelRouting = .both
	static let neutral = Self()

	var normalized: Self {
		var value = self
		value.pan = Self.bounded(pan, -1...1, fallback: 0)
		value.balance = Self.bounded(balance, -1...1, fallback: 0)
		value.width = Self.bounded(width, 0...2, fallback: 1)
		return value
	}

	static func bounded(_ value: Double, _ range: ClosedRange<Double>, fallback: Double) -> Double {
		value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : fallback
	}

	func matrix(gain: Double) -> StereoMixMatrix {
		let value = normalized
		func transform(_ left: Double, _ right: Double) -> (Double, Double) {
			var l = left, r = right
			switch value.routing {
			case .both: break
			case .left: r = l
			case .right: l = r
			case .swap: swap(&l, &r)
			}
			let mid = (l + r) / 2, side = (l - r) / 2 * value.width
			l = mid + side
			r = mid - side
			// Move stereo material toward either side while preserving both input channels.
			let angle = (value.pan + 1) * Double.pi / 4
			if value.pan < 0 {
				l = (l - r * value.pan) / (1 - value.pan) * sqrt(2) * cos(angle)
				r *= sqrt(2) * sin(angle)
			} else if value.pan > 0 {
				r = (r + l * value.pan) / (1 + value.pan) * sqrt(2) * sin(angle)
				l *= sqrt(2) * cos(angle)
			}
			l *= 1 - max(value.balance, 0)
			r *= 1 + min(value.balance, 0)
			return (l * gain, r * gain)
		}
		let a = transform(1, 0), b = transform(0, 1)
		return StereoMixMatrix(ll: a.0, lr: b.0, rl: a.1, rr: b.1)
	}
}

nonisolated struct StereoMixMatrix: Equatable, Sendable {
	var ll: Double = 1, lr: Double = 0, rl: Double = 0, rr: Double = 1
	static let silent = Self(ll: 0, lr: 0, rl: 0, rr: 0)
}

nonisolated struct ClipAudioMix: Codable, Equatable, Sendable {
	var stereo = TrackStereoMix.neutral
	var volumeDB: Double = 0
	var masterDB: Double = 0
	var muted = false
	static let neutral = Self()
	var normalized: Self {
		var value = self
		value.stereo = stereo.normalized
		value.volumeDB = TrackStereoMix.bounded(volumeDB, -60...12, fallback: 0)
		value.masterDB = TrackStereoMix.bounded(masterDB, -60...12, fallback: 0)
		return value
	}
	var matrix: StereoMixMatrix {
		let value = normalized
		return value.stereo.matrix(gain: value.muted ? 0 : pow(10, (value.volumeDB + value.masterDB) / 20))
	}
	@MainActor func audioMix(tracks: [AVAssetTrack], media: StereoMedia) throws -> (AVAudioMix, [TrackMixProcessor]) {
		let mix = AVMutableAudioMix()
		var processors: [TrackMixProcessor] = []
		mix.inputParameters = try tracks.map { track in
			let processor = TrackMixProcessor(matrix: matrix, media: media)
			let parameters = AVMutableAudioMixInputParameters(track: track)
			parameters.audioTapProcessor = try processor.makeTap()
			processors.append(processor)
			return parameters
		}
		return (mix, processors)
	}
}

extension StereoMixMatrix {
	func applying(after first: Self) -> Self {
		Self(ll: ll * first.ll + lr * first.rl, lr: ll * first.lr + lr * first.rr,
			rl: rl * first.ll + rr * first.rl, rr: rl * first.lr + rr * first.rr)
	}
}
