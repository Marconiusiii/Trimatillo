import AVFoundation
import CoreImage
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

extension ProjectMediaSource {
	@concurrent static func readImageFile(_ url: URL) async throws -> Data {
		try Task.checkCancellation()
		return try Data(contentsOf: url)
	}

	@concurrent static func decodedImage(_ data: Data) async throws -> CIImage {
		try Task.checkCancellation()
		guard let source = CGImageSourceCreateWithData(data as CFData, nil),
			let identifier = CGImageSourceGetType(source), let type = UTType(identifier as String),
			[type.conforms(to: .jpeg), type.conforms(to: .png), type.conforms(to: .heic), type.conforms(to: .heif)].contains(true),
			let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
			let width = properties[kCGImagePropertyPixelWidth] as? Int,
			let height = properties[kCGImagePropertyPixelHeight] as? Int,
			(1...16384).contains(width), (1...16384).contains(height), width * height <= 100_000_000,
			let image = CIImage(data: data, options: [.applyOrientationProperty: true]), !image.extent.isEmpty else {
			throw ProjectFailure("Could not open the image. Choose a JPEG, PNG, or HEIF image up to 100 megapixels.")
		}
		return image
	}

	@concurrent static func imageSource(data: Data, name: String, reference: Reference) async throws -> Self {
		let image = try await decodedImage(data)
		return Self(name: name, reference: reference, duration: ProjectTime(seconds: 5),
			picture: ProjectPicture(width: Int(image.extent.width), height: Int(image.extent.height), frame: ProjectTime(CMTime(value: 1, timescale: 30))),
			hasAudio: false, stillImage: true)
	}

	@MainActor static func photoImage(_ id: String, data: Data) async throws -> Self {
		let photo = try await photoAsset(id, cloud: nil)
		guard photo.mediaType == .image else { throw ProjectFailure("Choose the original image in Photo Library.") }
		let name = PHAssetResource.assetResources(for: photo).first { $0.type == .photo || $0.type == .fullSizePhoto }?.originalFilename ?? "Image"
		let mapping = PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: [id])[id]
		let cloud = (try? mapping?.get())?.stringValue
		return try await imageSource(data: data, name: name, reference: .photos(local: id, cloud: cloud))
	}

	@MainActor func loadStillImage() async throws -> CIImage {
		let data: Data
		switch reference {
		case .file(let bookmark):
			var stale = false
			let url = try URL(resolvingBookmarkData: bookmark, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale)
			let scoped = url.startAccessingSecurityScopedResource()
			defer { if scoped { url.stopAccessingSecurityScopedResource() } }
			data = try await Self.readImageFile(url)
		case .photos(let local, let cloud):
			let photo = try await Self.photoAsset(local, cloud: cloud)
			let request = StillPhotoRequest()
			data = try await withTaskCancellationHandler {
				try await request.load(photo)
			} onCancel: { Task { @MainActor in request.cancel() } }
		default: throw CocoaError(.fileReadCorruptFile)
		}
		return try await Self.decodedImage(data)
	}

	@concurrent static func imagePreview(_ data: Data) async throws -> UIImage {
		_ = try await decodedImage(data)
		guard let source = CGImageSourceCreateWithData(data as CFData, nil),
			let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
				kCGImageSourceCreateThumbnailFromImageAlways: true,
				kCGImageSourceCreateThumbnailWithTransform: true,
				kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
		return UIImage(cgImage: image)
	}
}

@MainActor private final class StillPhotoRequest {
	private var identifier: PHImageRequestID?
	private var continuation: CheckedContinuation<Data, Error>?
	func load(_ photo: PHAsset) async throws -> Data {
		try Task.checkCancellation()
		let options = PHImageRequestOptions()
		options.isNetworkAccessAllowed = true
		options.version = .current
		options.deliveryMode = .highQualityFormat
		return try await withCheckedThrowingContinuation { continuation in
			self.continuation = continuation
			identifier = PHImageManager.default().requestImageDataAndOrientation(for: photo, options: options) { data, _, _, _ in
				Task { @MainActor in
					guard let continuation = self.continuation else { return }
					self.continuation = nil
					self.identifier = nil
					if let data { continuation.resume(returning: data) }
					else { continuation.resume(throwing: ProjectFailure("Download the image in Photos, then reopen it.")) }
				}
			}
		}
	}
	func cancel() {
		if let identifier { PHImageManager.default().cancelImageRequest(identifier) }
		identifier = nil
		continuation?.resume(throwing: CancellationError())
		continuation = nil
	}
}
