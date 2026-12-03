// Standalone macOS regression check using the app's assembly-track selector.
// From the repository root:
// xcrun swiftc -parse-as-library -swift-version 5 trimiOS/ProjectVideoTracks.swift Prototypes/MixedMedia/Check.swift -o /tmp/trimatillo-mixed-check
// /tmp/trimatillo-mixed-check /tmp/trimatillo-mixed-results
// Use a fresh output directory for each run. Requires access to the system video encoder.
// This exercises native composition/export, not the app UI or physical-device playback.

import AVFoundation
import CoreImage
import Foundation

struct CheckFailure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}
func require(_ value: Bool, _ message: String) throws { if !value { throw CheckFailure(message) } }

@main struct MixedMediaCheck {
    static func makeVideo(_ root: URL, name: String, width: Int, height: Int, fps: Int32, rotated: Bool, color: CIColor) async throws -> URL {
        let url = root.appendingPathComponent(name + ".mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        if rotated { input.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(height), ty: 0) }
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
        writer.add(input)
        try require(writer.startWriting(), "writer start: \(String(describing: writer.error))")
        writer.startSession(atSourceTime: .zero)
        var pixel: CVPixelBuffer?
        try require(CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pixel) == kCVReturnSuccess, "pixel allocation")
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        // An off-center white marker makes orientation errors visible in decoded frames.
        let base = CIImage(color: color).cropped(to: bounds)
        let marker = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: width / 4, height: height / 4))
        CIContext().render(marker.composited(over: base), to: pixel!)
        for frame in 0..<fps {
            let deadline = Date().addingTimeInterval(20)
            while !input.isReadyForMoreMediaData {
                try require(writer.status == .writing && Date() < deadline, "video writer stalled")
                try await Task.sleep(for: .milliseconds(2))
            }
            try require(adaptor.append(pixel!, withPresentationTime: CMTime(value: Int64(frame), timescale: fps)), "append video")
        }
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
        input.markAsFinished()
        await writer.finishWriting()
        try require(writer.status == .completed, "video write failed")
        let audioURL = root.appendingPathComponent(name + ".caf")
        let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000)!
        buffer.frameLength = 48000
        let frequency = color.red > 0.5 ? 440.0 : color.green > 0.5 ? 660.0 : 880.0
        for channel in 0..<2 { for frame in 0..<48000 {
            buffer.floatChannelData![channel][frame] = Float(0.1 * sin(Double(frame) * 2 * .pi * frequency / 48000))
        } }
        do { let file = try AVAudioFile(forWriting: audioURL, settings: format.settings); try file.write(from: buffer) }
        let combined = AVMutableComposition()
        let videoAsset = AVURLAsset(url: url)
        let videoInput = try await videoAsset.loadTracks(withMediaType: .video)[0]
        let audioAsset = AVURLAsset(url: audioURL)
        let audioInput = try await audioAsset.loadTracks(withMediaType: .audio)[0]
        let videoOutput = combined.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
        try videoOutput.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)), of: videoInput, at: .zero)
        videoOutput.preferredTransform = try await videoInput.load(.preferredTransform)
        let audioOutput = combined.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
        try audioOutput.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)), of: audioInput, at: .zero)
        let movie = root.appendingPathComponent(name + "-with-audio.mov")
        let mux = AVAssetExportSession(asset: combined, presetName: AVAssetExportPresetPassthrough)!
        try await mux.export(to: movie, as: .mov)
        return movie
    }

    @MainActor static func check(_ urls: [URL], root: URL, name: String, size: CGSize = CGSize(width: 1280, height: 720)) async throws {
        let composition = AVMutableComposition()
        var outputs: [AVMutableCompositionTrack] = []
        let audioOutput = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
        var instructions: [AVMutableVideoCompositionInstruction] = []
        for (index, url) in urls.enumerated() {
            let asset = AVURLAsset(url: url)
            let input = try await asset.loadTracks(withMediaType: .video)[0]
            let range = try await input.load(.timeRange)
            print("\(name) clip \(index): size \(try await input.load(.naturalSize)), compatible track \(composition.mutableTrack(compatibleWith: input)?.trackID.description ?? "none")")
            let start = CMTime(value: Int64(index), timescale: 1)
            let reused = ProjectVideoTracks.reusableTrack(for: input, in: composition, ownedTracks: outputs, at: start)
            let output: AVMutableCompositionTrack
            if let reused { output = reused } else {
                output = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
                outputs.append(output)
            }
            try output.insertTimeRange(range, of: input, at: start)
            let audio = try await asset.loadTracks(withMediaType: .audio)[0]
            try audioOutput.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 1)), of: audio, at: start)
            let natural = try await input.load(.naturalSize)
            let transform = try await input.load(.preferredTransform)
            let rect = CGRect(origin: .zero, size: natural).applying(transform)
            let scale = min(size.width / rect.width, size.height / rect.height)
            let fit = transform.concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY)).concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(translationX: (size.width - rect.width * scale) / 2, y: (size.height - rect.height * scale) / 2))
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: output)
            layer.setTransform(fit, at: start)
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: start, duration: CMTime(value: 1, timescale: 1))
            instruction.layerInstructions = [layer]
            instructions.append(instruction)
        }
        let video = AVMutableVideoComposition()
        video.renderSize = size
        video.frameDuration = CMTime(value: 1, timescale: 30)
        video.instructions = instructions
        // Decode the composed frames as well as the exported movie. Export alone
        // does not demonstrate that timeline frame requests can be fulfilled.
        let reader = try AVAssetReader(asset: composition)
        let decoded = AVAssetReaderVideoCompositionOutput(videoTracks: outputs, videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        decoded.videoComposition = video
        reader.add(decoded)
        try require(reader.startReading(), "composition reader start")
        var frameCount = 0
        while decoded.copyNextSampleBuffer() != nil { frameCount += 1 }
        try require(reader.status == .completed && frameCount >= urls.count * 23, "composition frame decoding: status \(reader.status.rawValue), frames \(frameCount), error \(String(describing: reader.error))")
        do {
            try require(outputs.count == Set(urls).count, "incompatible video formats must use separate assembly tracks; identical sources should reuse")
            let input = try await AVURLAsset(url: urls[0]).loadTracks(withMediaType: .video)[0]
            try require(ProjectVideoTracks.reusableTrack(for: input, in: composition, ownedTracks: [], at: CMTime(value: 99, timescale: 1)) == nil, "must not reuse a different logical timeline's assembly track")
            try require(ProjectVideoTracks.reusableTrack(for: input, in: composition, ownedTracks: outputs, at: .zero) == nil, "must not reuse overlapping media")
        }
        let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality)!
        export.videoComposition = video
        let destination = root.appendingPathComponent(name + ".mp4")
        try await export.export(to: destination, as: .mp4)
        let rendered = AVURLAsset(url: destination)
        try require(abs(try await rendered.load(.duration).seconds - Double(urls.count)) < 0.04, "export duration")
        let generator = AVAssetImageGenerator(asset: rendered)
        for index in urls.indices {
            let image = try await generator.image(at: CMTime(seconds: Double(index) + 0.5, preferredTimescale: 600)).image
            try require(image.width == Int(size.width) && image.height == Int(size.height), "output size")
            try checkPicture(image, source: urls[index], size: size)
        }
        try await checkAudio(rendered, urls: urls)
        print("PASS \(name): compatible assembly, composed frames, export, dimensions, duration and synchronized audio")
    }
    static func checkPicture(_ image: CGImage, source: URL, size: CGSize) throws {
        let ci = CIImage(cgImage: image)
        let context = CIContext()
        func pixel(_ x: Double, _ y: Double) -> [UInt8] {
            var rgba = [UInt8](repeating: 0, count: 4)
            context.render(ci, toBitmap: &rgba, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
            return rgba
        }
        let landscape = source.lastPathComponent.hasPrefix("landscape")
        let rotated = source.lastPathComponent.contains("rotated")
        let channel = landscape ? 0 : rotated ? 2 : 1
        let center = pixel(size.width / 2, size.height / 2)
        try require(center[channel] > 180 && (0..<3).filter { $0 != channel }.allSatisfy { center[$0] < 60 }, "wrong clip color: \(center)")
        let aspect = landscape ? 16.0 / 9 : 9.0 / 16
        let width = min(size.width, size.height * aspect)
        let height = width / aspect
        let x = (size.width - width) / 2
        let y = (size.height - height) / 2
        // Core Image uses bottom-left coordinates; the movie transform uses top-left.
        // A clockwise quarter turn moves the lower-left marker to the upper-left.
        let marker = pixel(x + width * 0.1, y + height * (rotated ? 0.9 : 0.1))
        try require(marker.prefix(3).allSatisfy { $0 > 180 }, "rotation marker: \(marker), \(source.lastPathComponent)")
        if x > 4 {
            try require(pixel(x - 3, size.height / 2).prefix(3).allSatisfy { $0 < 35 }, "portrait must fit with side bars")
            try require(pixel(x + 3, size.height / 2)[channel] > 150, "portrait width is incorrect")
        }
        if y > 4 {
            try require(pixel(size.width / 2, y - 3).prefix(3).allSatisfy { $0 < 35 }, "landscape must fit with bars above and below")
            try require(pixel(size.width / 2, y + 3)[channel] > 150, "landscape height is incorrect")
        }
    }
    static func checkAudio(_ asset: AVAsset, urls: [URL]) async throws {
        let track = try await asset.loadTracks(withMediaType: .audio)[0]
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMIsFloatKey: true, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsNonInterleaved: false, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2])
        reader.add(output)
        try require(reader.startReading(), "audio reader start")
        var samples = [Float](repeating: 0, count: urls.count * 48000)
        var covered = Set<Int>()
        while let sample = output.copyNextSampleBuffer() {
            let count = CMSampleBufferGetNumSamples(sample)
            let format = AVAudioFormat(cmAudioFormatDescription: CMSampleBufferGetFormatDescription(sample)!)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count))!
            buffer.frameLength = AVAudioFrameCount(count)
            try require(CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(count), into: buffer.mutableAudioBufferList) == noErr, "audio copy")
            let data = buffer.audioBufferList.pointee.mBuffers.mData!.assumingMemoryBound(to: Float.self)
            let first = Int((CMSampleBufferGetPresentationTimeStamp(sample).seconds * 48000).rounded())
            for i in 0..<count where (0..<samples.count).contains(first + i) {
                samples[first + i] = data[i * 2]
                covered.insert(first + i)
            }
        }
        try require(reader.status == .completed, "audio decoding")
        for (index, url) in urls.enumerated() {
            let range = (index * 48000 + 4800)..<(index * 48000 + 43200)
            try require(range.allSatisfy { covered.contains($0) }, "missing audio in clip \(index)")
            let crossings = range.dropFirst().filter { samples[$0-1] <= 0 && samples[$0] > 0 }.count
            let frequency = Double(crossings) / 0.8
            let expected = url.lastPathComponent.hasPrefix("landscape") ? 440.0 : url.lastPathComponent.contains("rotated") ? 880.0 : 660.0
            try require(abs(frequency - expected) < 5, "audio belongs to wrong clip at \(index): \(frequency), expected \(expected)")
        }
    }
    static func run() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let landscape = try await makeVideo(root, name: "landscape-720p-24fps", width: 1280, height: 720, fps: 24, rotated: false, color: .red)
        let portrait = try await makeVideo(root, name: "portrait-720p-30fps", width: 720, height: 1280, fps: 30, rotated: false, color: .green)
        let rotated = try await makeVideo(root, name: "portrait-rotated-1080p-60fps", width: 1920, height: 1080, fps: 60, rotated: true, color: .blue)
        try await check([landscape, portrait, rotated], root: root, name: "landscape-first")
        try await check([rotated, landscape, portrait], root: root, name: "portrait-first", size: CGSize(width: 1080, height: 1920))
        try await check([landscape, landscape, portrait, rotated, portrait], root: root, name: "repeated-formats")
    }
    static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data("FAIL: \(error)\n".utf8))
            exit(1)
        }
    }

}
