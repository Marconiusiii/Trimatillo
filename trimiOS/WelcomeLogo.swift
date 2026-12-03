import SwiftUI
import UIKit
import ImageIO

struct WelcomeLogo: View {
	let animate: Bool
	@Environment(\.accessibilityReduceMotion) private var reduceMotion
	@Environment(\.scenePhase) private var scenePhase

	var body: some View {
		WelcomeLogoImage(animate: animate && !reduceMotion && scenePhase == .active)
	}
}

private struct WelcomeLogoImage: UIViewRepresentable {
	let animate: Bool

	func makeUIView(context: Context) -> UIImageView {
		let view = UIImageView(image: UIImage(named: "WelcomeLogo"))
		view.contentMode = .scaleAspectFit
		view.isAccessibilityElement = false
		view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
		view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
		return view
	}

	func updateUIView(_ view: UIImageView, context: Context) {
		guard animate else {
			view.stopAnimating()
			view.animationImages = nil
			return
		}
		if view.animationImages == nil {
			// Decode only enough pixels for the 96-point logo, rather than holding
			// all 90 full-resolution source images in memory.
			let pixels = 96 * view.traitCollection.displayScale
			let options: [CFString: Any] = [
				kCGImageSourceCreateThumbnailFromImageAlways: true,
				kCGImageSourceThumbnailMaxPixelSize: pixels,
				kCGImageSourceCreateThumbnailWithTransform: true
			]
			let frames = (1...90).compactMap { index -> UIImage? in
				let name = String(format: "tomato-%03d", index)
				guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "WelcomeAnimation")
					?? Bundle.main.url(forResource: name, withExtension: "png"),
					let source = CGImageSourceCreateWithURL(url as CFURL, nil),
					let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
				return UIImage(cgImage: image)
			}
			guard frames.count == 90 else { return }
			view.animationImages = frames
			view.animationDuration = 3
			view.animationRepeatCount = 0
		}
		if !view.isAnimating { view.startAnimating() }
	}

	static func dismantleUIView(_ view: UIImageView, coordinator: ()) {
		view.stopAnimating()
		view.animationImages = nil
	}
}
