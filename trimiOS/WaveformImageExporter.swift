import AVFoundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum WaveformImageFormat: String, CaseIterable {
	case svg, png

	var title: String {
		switch self {
		case .svg: "SVG (Scalable Image)"
		case .png: "PNG (Grayscale Image)"
		}
	}

	var contentType: UTType { self == .svg ? .svg : .png }
}

nonisolated struct WaveformImageOptions: Equatable, Sendable {
	enum Height: String, CaseIterable {
		case fitToPage = "Fit to Page"
		case audioLevels = "Use Audio Levels"
	}

	enum Detail: Int, CaseIterable {
		case moreDetail = 60
		case widerSpacing = 50

		var title: String { "\(rawValue) sample positions" }
		var strokeWidth: Int { self == .moreDetail ? 4 : 5 }
	}

	var height = Height.fitToPage
	var detail = Detail.moreDetail
}

nonisolated enum WaveformImageExporter {
	private static let widthInches = 11
	private static let heightInches = 8.5
	private static let unitsPerInch: CGFloat = 100
	private static let width = CGFloat(widthInches) * unitsPerInch
	private static let height = heightInches * unitsPerInch
	private static let dpi = 300
	private static let pageMargin = 0.5 * unitsPerInch
	private static let brailleBandHeight = 1.5 * unitsPerInch
	private static let centerlineWidth: CGFloat = 5
	private static let waveformGray: CGFloat = 128.0 / 255
	private static let brailleBandTop = height - pageMargin - brailleBandHeight
	// Keep the outer edge of each rounded stroke inside the artwork area.
	private static let plotInset = pageMargin + centerlineWidth / 2
	private static let centerY = (pageMargin + brailleBandTop) / 2

	enum ExportError: LocalizedError {
		case noAudio, cannotEncode

		var errorDescription: String? {
			switch self {
			case .noAudio: "Choose a passage that contains audio."
			case .cannotEncode: "The waveform image could not be created."
			}
		}
	}


	@concurrent static func export(asset: AVAsset, mix: AVAudioMix?, format: WaveformImageFormat,
		options: WaveformImageOptions, name: String) async throws -> ExportFile {
		var peaks = try await AudioWaveformAnalyzer.samples(asset: asset, count: options.detail.rawValue, mix: mix, sampleRate: 48000, clampPeaks: false)
		guard !peaks.isEmpty else { throw ExportError.noAudio }
		if options.height == .fitToPage, let peak = peaks.max(), peak > 0 { peaks = peaks.map { $0 / peak } }
		else { peaks = peaks.map { min($0, 1) } }
		try Task.checkCancellation()
		let file = try ExportFile(name: name, suffix: format.rawValue)
		switch format {
		case .svg: try svg(peaks, detail: options.detail).write(to: file.url, atomically: true, encoding: .utf8)
		case .png: try writePNG(peaks, detail: options.detail, to: file.url)
		}
		try Task.checkCancellation()
		return file
	}

	private static func sampleLines(_ peaks: [Float]) -> [(index: Int, x: CGFloat, top: CGFloat, bottom: CGFloat)] {
		let step = (width - plotInset * 2) / CGFloat(max(1, peaks.count - 1))
		return peaks.enumerated().compactMap { index, peak in
			guard peak > 0 else { return nil }
			let halfHeight = CGFloat(peak) * (centerY - plotInset)
			return (index + 1, plotInset + CGFloat(index) * step, centerY - halfHeight, centerY + halfHeight)
		}
	}

	private static func svg(_ peaks: [Float], detail: WaveformImageOptions.Detail) -> String {
		let coordinateLocale = Locale(identifier: "en_US_POSIX")
		func coordinate(_ value: CGFloat) -> String {
			String(format: "%.2f", locale: coordinateLocale, Double(value))
		}
		let lines = sampleLines(peaks).map { sample in
			let x = coordinate(sample.x)
			return """
			\t<line id="sample-\(sample.index)" x1="\(x)" y1="\(coordinate(sample.top))" x2="\(x)" y2="\(coordinate(sample.bottom))" />
			"""
		}.joined(separator: "\n")
		return """
		<svg xmlns="http://www.w3.org/2000/svg" width="\(widthInches)in" height="\(heightInches)in" viewBox="0 0 \(Int(width)) \(Int(height))">
		<title>Audio waveform</title>
		<desc>Vertical lines show audio peaks over the selected passage, from left to right. Silent sections have only the centerline.</desc>

		<style>
		\t.waveform {
		\t\tstroke: gray;
		\t\tstroke-width: \(detail.strokeWidth);
		\t\tstroke-linecap: round;
		\t}

		\t.centerline {
		\t\tstroke: black;
		\t\tstroke-width: \(Int(centerlineWidth));
		\t\tstroke-linecap: round;
		\t}
		</style>

		<!-- Solid white background -->
		<rect id="background" x="0" y="0" width="\(Int(width))" height="\(Int(height))" fill="white" />

		<!-- Peak samples in time order. Gaps in the numbering mark silent samples. -->
		<g id="waveform-samples" class="waveform">
		\(lines)
		</g>

		<!-- Draw the centerline last so it stays black where the strokes meet. -->
		<line id="centerline" class="centerline" x1="\(coordinate(plotInset))" y1="\(Int(centerY))" x2="\(coordinate(width - plotInset))" y2="\(Int(centerY))" />

		<!-- Add braille here. The blank band runs from y=\(Int(brailleBandTop)) to y=\(Int(height - pageMargin)). -->
		</svg>

		"""
	}

	private static func writePNG(_ peaks: [Float], detail: WaveformImageOptions.Detail, to url: URL) throws {
		let scale = CGFloat(dpi) / unitsPerInch
		guard let context = CGContext(data: nil, width: Int((width * scale).rounded()),
									height: Int((height * scale).rounded()), bitsPerComponent: 8, bytesPerRow: 0,
									space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
		else { throw ExportError.cannotEncode }
		context.scaleBy(x: scale, y: scale)
		context.translateBy(x: 0, y: height)
		context.scaleBy(x: 1, y: -1)
		context.setFillColor(gray: 1, alpha: 1)
		context.fill(CGRect(x: 0, y: 0, width: width, height: height))
		context.setLineWidth(CGFloat(detail.strokeWidth))
		context.setLineCap(.round)
		context.setStrokeColor(gray: waveformGray, alpha: 1)
		for sample in sampleLines(peaks) {
			context.move(to: CGPoint(x: sample.x, y: sample.top))
			context.addLine(to: CGPoint(x: sample.x, y: sample.bottom))
		}
		context.strokePath()
		context.setLineWidth(centerlineWidth)
		context.setStrokeColor(gray: 0, alpha: 1)
		context.move(to: CGPoint(x: plotInset, y: centerY))
		context.addLine(to: CGPoint(x: width - plotInset, y: centerY))
		context.strokePath()

		guard let image = context.makeImage(),
			let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
		else { throw ExportError.cannotEncode }
		CGImageDestinationAddImage(output, image, [
			kCGImagePropertyDPIWidth: dpi,
			kCGImagePropertyDPIHeight: dpi,
		] as CFDictionary)
		guard CGImageDestinationFinalize(output) else { throw ExportError.cannotEncode }
	}
}
