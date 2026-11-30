import AVFoundation
import Accelerate
import MediaToolbox

// Retain prepared stereo ranges for as long as a player, reader, or export uses its mix.
final class StereoMedia {
	private struct RangeKey: Hashable {
		let url: URL?
		let assetID: ObjectIdentifier?
		let trackID: CMPersistentTrackID
		let start: CMTime
		let duration: CMTime
	}
	private var ranges: [RangeKey: (file: ExportFile, asset: AVURLAsset, track: AVAssetTrack)] = [:]

	func source(_ asset: AVAsset, track: AVAssetTrack, range: CMTimeRange) async throws -> (AVAssetTrack, CMTimeRange) {
		let formats = try await track.load(.formatDescriptions)
		if !formats.isEmpty && formats.allSatisfy({ CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee.mChannelsPerFrame == 2 }) {
			return (track, range)
		}
		let url = (asset as? AVURLAsset)?.url
		let key = RangeKey(url: url, assetID: url == nil ? ObjectIdentifier(asset) : nil, trackID: track.trackID, start: range.start, duration: range.duration)
		let local = CMTimeRange(start: .zero, duration: range.duration)
		if let cached = ranges[key] { return (cached.track, local) }
		let file = try await Self.convert(asset, track: track, range: range, rate: formats.first.flatMap {
			CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee.mSampleRate
		} ?? 48000)
		let stereoAsset = AVURLAsset(url: file.url)
		guard let converted = try await stereoAsset.loadTracks(withMediaType: .audio).first else {
			throw CocoaError(.fileReadCorruptFile)
		}
		ranges[key] = (file, stereoAsset, converted)
		return (converted, local)
	}

	@concurrent private static func convert(_ asset: AVAsset, track: AVAssetTrack, range: CMTimeRange, rate: Double) async throws -> ExportFile {
		let file = try ExportFile(name: "Stereo", suffix: "caf")
		let reader = try AVAssetReader(asset: asset)
		let output = AVAssetReaderAudioMixOutput(audioTracks: [track], audioSettings: [
			AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: 2, AVSampleRateKey: rate,
			AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false
		])
		reader.timeRange = range
		output.alwaysCopiesSampleData = false
		guard reader.canAdd(output) else { throw CocoaError(.featureUnsupported) }
		reader.add(output)
		let audio = try AVAudioFile(forWriting: file.url, settings: [
			AVFormatIDKey: kAudioFormatAppleLossless, AVNumberOfChannelsKey: 2,
			AVSampleRateKey: rate, AVEncoderBitDepthHintKey: 24
		], commonFormat: .pcmFormatFloat32, interleaved: true)
		guard reader.startReading() else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
		defer { reader.cancelReading() }
		var buffer: AVAudioPCMBuffer?
		while let sample = output.copyNextSampleBuffer() {
			try Task.checkCancellation()
			let count = CMSampleBufferGetNumSamples(sample)
			guard count > 0 else { continue }
			if Int(buffer?.frameCapacity ?? 0) < count {
				buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(count))
			}
			guard let buffer else { throw CocoaError(.fileReadTooLarge) }
			buffer.frameLength = AVAudioFrameCount(count)
			let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(count), into: buffer.mutableAudioBufferList)
			guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
			try audio.write(from: buffer)
		}
		guard reader.status == .completed else { throw reader.error ?? CocoaError(.fileReadCorruptFile) }
		return file
	}
}

/// One state per composition audio track; no waits or model access on the render callback.
nonisolated final class TrackMixProcessor: @unchecked Sendable {
	private let media: StereoMedia
	private let lock = NSLock()
	private struct Settings {
		var matrix: StereoMixMatrix
		var smoothing: TrackAudioEffects.Smoothing?
		var inputGain: Double
	}
	private var target: Settings
	private var active: Settings
	private var dynamics = TrackDynamics()
	private var current: StereoMixMatrix
	private var format = AudioStreamBasicDescription()
	private var step = StereoMixMatrix.silent
	private var remaining = 0
	private var destination: StereoMixMatrix

	init(matrix: StereoMixMatrix, media: StereoMedia, smoothing: TrackAudioEffects.Smoothing? = nil, inputGain: Double = 1) {
		self.media = media
		target = Settings(matrix: matrix, smoothing: smoothing, inputGain: inputGain)
		active = target
		current = matrix
		destination = matrix
	}
	func update(_ matrix: StereoMixMatrix, smoothing: TrackAudioEffects.Smoothing?, inputGain: Double) {
		lock.withLock { target = Settings(matrix: matrix, smoothing: smoothing, inputGain: inputGain) }
	}

	func copyProcessor() -> TrackMixProcessor {
		let matrix = lock.withLock { target }
		return TrackMixProcessor(matrix: matrix.matrix, media: media, smoothing: matrix.smoothing, inputGain: matrix.inputGain)
	}

	func makeTap() throws -> MTAudioProcessingTap {
		var callbacks = MTAudioProcessingTapCallbacks(version: kMTAudioProcessingTapCallbacksVersion_0,
			clientInfo: Unmanaged.passRetained(self).toOpaque(),
			init: { _, info, storage in storage.pointee = info },
			finalize: { tap in Unmanaged<TrackMixProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release() },
			prepare: { tap, _, format in
				let state = Unmanaged<TrackMixProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
				state.prepare(format.pointee)
			}, unprepare: nil,
			process: { tap, requested, _, buffers, frames, flags in
				let status = MTAudioProcessingTapGetSourceAudio(tap, requested, buffers, flags, nil, frames)
				guard status == noErr else { frames.pointee = 0; return }
				let state = Unmanaged<TrackMixProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
				state.process(buffers, frames: frames.pointee)
			})
		var tap: MTAudioProcessingTap?
		let status = MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks,
			kMTAudioProcessingTapCreationFlag_PostEffects, &tap)
		guard status == noErr, let tap else {
			Unmanaged<TrackMixProcessor>.fromOpaque(callbacks.clientInfo!).release()
			throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
		}
		return tap
	}

	func prepare(_ value: AudioStreamBasicDescription) {
		format = value
		dynamics = TrackDynamics()
		dynamics.configure(active.smoothing, rate: value.mSampleRate)
	}

	func process(_ list: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
		if lock.try() {
			let settings = target
			lock.unlock()
			if active.smoothing != settings.smoothing { dynamics.configure(settings.smoothing, rate: format.mSampleRate) }
			active = settings
			let next = settings.matrix
			if next != destination {
				destination = next
				remaining = max(Int(format.mSampleRate * 0.01), 1)
				let n = Double(remaining)
				step = StereoMixMatrix(ll: (next.ll - current.ll) / n, lr: (next.lr - current.lr) / n,
					rl: (next.rl - current.rl) / n, rr: (next.rr - current.rr) / n)
			}
		}
		let buffers = UnsafeMutableAudioBufferListPointer(list)
		let planar = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
		guard format.mFormatID == kAudioFormatLinearPCM,
			(1...2).contains(format.mChannelsPerFrame),
			buffers.count >= (planar ? Int(format.mChannelsPerFrame) : 1) else { return }
		if !dynamics.enabled && remaining == 0 && current == StereoMixMatrix() { return }
		guard format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
			format.mFormatFlags & kAudioFormatFlagIsBigEndian == 0,
			format.mBitsPerChannel == 32, format.mChannelsPerFrame == 2,
			let leftData = buffers[0].mData,
			let rightData = buffers[planar ? 1 : 0].mData else {
			processOtherPCM(buffers, frames: frames, planar: planar)
			return
		}
		let left = leftData.assumingMemoryBound(to: Float.self)
		let right = rightData.assumingMemoryBound(to: Float.self)
		let stride = planar ? 1 : 2
		let offset = planar ? 0 : 1
		let capacity = min(Int(buffers[0].mDataByteSize), Int(buffers[planar ? 1 : 0].mDataByteSize)) / (4 * stride)
		let count = min(frames, capacity)
		if !dynamics.enabled, remaining == 0, current.lr == 0, current.rl == 0 {
			var leftGain = Float(current.ll)
			var rightGain = Float(current.rr)
			vDSP_vsmul(left, vDSP_Stride(stride), &leftGain, left, vDSP_Stride(stride), vDSP_Length(count))
			let rightStart = right.advanced(by: offset)
			vDSP_vsmul(rightStart, vDSP_Stride(stride), &rightGain, rightStart, vDSP_Stride(stride), vDSP_Length(count))
			return
		}
		for frame in 0..<count {
			advanceMatrix()
			let index = frame * stride
			let l = Double(left[index]), r = Double(right[index+offset])
			let gain = dynamics.enabled ? dynamics.gain(left: l * active.inputGain, right: r * active.inputGain) : 1
			left[index] = Float((l * current.ll + r * current.lr) * gain)
			right[index+offset] = Float((l * current.rl + r * current.rr) * gain)
		}
	}

	private func advanceMatrix() {
		if remaining > 0 {
			current.ll += step.ll
			current.lr += step.lr
			current.rl += step.rl
			current.rr += step.rr
			remaining -= 1
			if remaining == 0 { current = destination }
		}
	}

	private func processOtherPCM(_ buffers: UnsafeMutableAudioBufferListPointer, frames: Int, planar: Bool) {
		let channels = Int(format.mChannelsPerFrame)
		let bytes = Int(format.mBytesPerFrame) / (planar ? 1 : channels)
		let isFloat = format.mFormatFlags & kAudioFormatFlagIsFloat != 0
		let bigEndian = format.mFormatFlags & kAudioFormatFlagIsBigEndian != 0
		let signed = format.mFormatFlags & kAudioFormatFlagIsSignedInteger != 0
		let bits = Int(format.mBitsPerChannel)
		let shift = format.mFormatFlags & kAudioFormatFlagIsAlignedHigh == 0 ? 0 : bytes * 8 - bits
		guard (1...8).contains(bytes), bits <= bytes * 8,
			(isFloat && [32, 64].contains(bits) || !isFloat && bits > 0 && bits <= 32),
			let first = buffers[0].mData else { return }
		let stride = bytes * (planar ? 1 : channels)
		let rightBuffer = planar && channels == 2 ? 1 : 0
		guard let second = buffers[rightBuffer].mData else { return }
		let capacity = min(Int(buffers[0].mDataByteSize), Int(buffers[rightBuffer].mDataByteSize)) / stride
		let scale = pow(2, Double(bits - 1))
		func read(_ pointer: UnsafeMutableRawPointer) -> Double {
			var raw: UInt64 = 0
			let data = pointer.assumingMemoryBound(to: UInt8.self)
			for index in 0..<bytes { raw |= UInt64(data[index]) << (8 * (bigEndian ? bytes-1-index : index)) }
			if isFloat { return bits == 32 ? Double(Float(bitPattern: UInt32(truncatingIfNeeded: raw))) : Double(bitPattern: raw) }
			let mask = (UInt64(1) << bits) - 1
			raw = (raw >> shift) & mask
			if !signed { return (Double(raw) - scale) / scale }
			if raw & (UInt64(1) << (bits-1)) != 0 { raw |= ~mask }
			return Double(Int64(bitPattern: raw)) / scale
		}
		func write(_ value: Double, _ pointer: UnsafeMutableRawPointer) {
			let raw: UInt64
			if isFloat { raw = bits == 32 ? UInt64(Float(value).bitPattern) : value.bitPattern }
			else {
				let bounded = min(max(value.isFinite ? value : 0, -1), 1 - 1 / scale)
				let integer = Int64((bounded * scale).rounded()) + (signed ? 0 : Int64(scale))
				raw = (UInt64(bitPattern: integer) & ((UInt64(1) << bits) - 1)) << shift
			}
			let data = pointer.assumingMemoryBound(to: UInt8.self)
			for index in 0..<bytes { data[index] = UInt8(truncatingIfNeeded: raw >> (8 * (bigEndian ? bytes-1-index : index))) }
		}
		for frame in 0..<min(frames, capacity) {
			advanceMatrix()
			let leftPointer = first.advanced(by: frame * stride)
			let rightPointer = second.advanced(by: frame * stride + (planar || channels == 1 ? 0 : bytes))
			let left = read(leftPointer), right = read(rightPointer)
			let gain = dynamics.enabled ? dynamics.gain(left: left * active.inputGain, right: right * active.inputGain) : 1
			let l = (left * current.ll + right * current.lr) * gain
			let r = (left * current.rl + right * current.rr) * gain
			if channels == 1 { write((l+r)/2, leftPointer) }
			else { write(l, leftPointer); write(r, rightPointer) }
		}
	}

}

