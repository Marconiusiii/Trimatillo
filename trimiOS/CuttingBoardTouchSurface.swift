import SwiftUI
import Combine
import AVFoundation
import UIKit

extension DirectTouchScrubbing {
	func time(at x: CGFloat, width: CGFloat, startX: CGFloat, origin: CMTime, duration: CMTime) -> CMTime {
		guard width > 0 else { return origin }
		let fraction = Double(min(width, max(0, x)) / width)
		switch self {
		case .absolute:
			if fraction == 0 { return .zero }
			if fraction == 1 { return duration }
			return CMTime(seconds: fraction * duration.seconds, preferredTimescale: 600000)
		case .relative:
			let delta = (fraction - Double(startX / width)) * min(10, duration.seconds)
			let time = origin + CMTime(seconds: delta, preferredTimescale: 600000)
			return min(duration, max(.zero, time))
		}
	}
}

struct CuttingBoardTouchSurface: UIViewRepresentable {
	@AppStorage("timecodeFormat", store: EditorPreferences.shared) private var format = TimecodeFormat.milliseconds
	@AppStorage("controlColor", store: EditorPreferences.shared) private var color = ControlColor.teal
	@AppStorage("directTouchScrubbing", store: EditorPreferences.shared) private var scrubbing = DirectTouchScrubbing.absolute
	@ObservedObject var session: CuttingBoardSession
	let onClose: (() -> Void)?
	var projectActions: BoardProjectActions?

	func makeUIView(context: Context) -> TimelineSurface { TimelineSurface(session, onClose: onClose, projectActions: projectActions) }
	func updateUIView(_ view: TimelineSurface, context: Context) {
		view.projectActions = projectActions
		view.controlColor = color
		view.scrubbing = scrubbing
		view.format = format
		view.updatePosition()
	}
}

@MainActor @objc protocol TimelineGestureHandling {
	func closeEditor()
	func announcePosition()
	func openTransitions()
	func toggle()
	func scrub(_ hold: UILongPressGestureRecognizer)
	func swipe(_ gesture: UISwipeGestureRecognizer)
}

extension TimelineGestureHandling where Self: UIView {
	func installTimelineGestures(projectTimeline: Bool, captioning: Bool = false, transitions: Bool = false, placement: Bool = false, join: Selector? = nil) {
		accessibilityDirectTouchOptions = [.silentOnTouch]
		isMultipleTouchEnabled = true

		let closeTap = UITapGestureRecognizer(target: self, action: #selector(closeEditor))
		closeTap.numberOfTapsRequired = 3
		addGestureRecognizer(closeTap)

		let hold = UILongPressGestureRecognizer(target: self, action: #selector(scrub(_:)))
		hold.numberOfTapsRequired = 1
		hold.minimumPressDuration = 0.35
		if let join {
			let joinTap = UITapGestureRecognizer(target: self, action: join)
			joinTap.numberOfTapsRequired = 2
			joinTap.require(toFail: closeTap)
			joinTap.require(toFail: hold)
			addGestureRecognizer(joinTap)
		}

		closeTap.require(toFail: hold)
		addGestureRecognizer(hold)
		let positionTap = UITapGestureRecognizer(target: self, action: #selector(announcePosition))
		positionTap.numberOfTouchesRequired = 3
		addGestureRecognizer(positionTap)

		let transitionTap = transitions ? UITapGestureRecognizer(target: self, action: #selector(openTransitions)) : nil
		if let transitionTap {
			transitionTap.numberOfTouchesRequired = 4
			addGestureRecognizer(transitionTap)
		}
		let horizontal: [UISwipeGestureRecognizer.Direction] = [.left, .right]
		let all = horizontal + [.up, .down]
		let groups = [all, projectTimeline && !captioning ? all : horizontal + [.down], all,
			projectTimeline ? (transitions ? all : []) : (placement ? all : horizontal)]
		for (index, directions) in groups.enumerated() {
			let count = index + 1
			for direction in directions {
				let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swipe(_:)))
				swipe.numberOfTouchesRequired = count
				swipe.direction = direction
				if count == 1 { swipe.require(toFail: hold) }
				if count == 3 { positionTap.require(toFail: swipe) }
				if count == 4 { transitionTap?.require(toFail: swipe) }
				addGestureRecognizer(swipe)
			}
		}
		let tap = UITapGestureRecognizer(target: self, action: #selector(toggle))
		tap.numberOfTouchesRequired = 2
		tap.numberOfTapsRequired = 2
		addGestureRecognizer(tap)
	}
}

final class TimelineSurface: UIView, TimelineGestureHandling {
	let session: CuttingBoardSession
	private var positionObservation: AnyCancellable?
	private let video = AVPlayerLayer()
	private let rangeTrack = CALayer()
	private let selection = CALayer()
	private let rangeStart = CALayer()
	private let rangeEnd = CALayer()
	private let cursor = CALayer()
	private let visualStatus = DirectTouchVisualStatus()
	private var origin: CMTime = .zero
	private let onClose: (() -> Void)?
	var scrubbing = DirectTouchScrubbing.absolute
	var format = TimecodeFormat.milliseconds
	private var scrubStartX: CGFloat = 0
	private var scrubGeneration: Int?
	private var previousSize = CGSize.zero

	var projectActions: BoardProjectActions?

	init(_ session: CuttingBoardSession, onClose: (() -> Void)?, projectActions: BoardProjectActions? = nil) {
		self.projectActions = projectActions
		self.onClose = onClose
		self.session = session
		super.init(frame: .zero)
		isAccessibilityElement = true
		accessibilityLabel = onClose == nil ? "Clip preview" : "Direct Touch Editor"
		accessibilityTraits = onClose == nil ? [.image] : [.allowsDirectInteraction]
		layer.cornerRadius = 0
		layer.masksToBounds = true
		video.player = session.hasVideo ? session.player : nil
		video.videoGravity = .resizeAspect
		layer.addSublayer(video)
		layer.addSublayer(rangeTrack)
		layer.addSublayer(selection)
		layer.addSublayer(rangeStart)
		layer.addSublayer(rangeEnd)
		layer.addSublayer(cursor)
		applyColors()
		registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) { (view: TimelineSurface, _: UITraitCollection) in
			view.applyColors()
		}

		positionObservation = session.playhead.$position.removeDuplicates().sink { [weak self] time in
			self?.updatePosition(at: time)
		}
		guard onClose != nil else { return }
		addSubview(visualStatus)
		installTimelineGestures(projectTimeline: false, placement: projectActions != nil, join: #selector(openJoin))
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) { fatalError() }

	@objc func openTransitions() {}

	@objc func announcePosition() {
		let time = session.rate > 0 && session.player.rate > 0 ? session.player.currentTime() : session.position
		let position = time.isNumeric ? min(session.duration, max(.zero, time)) : session.position
		UIAccessibility.post(notification: .announcement, argument: session.timecode(position, format: format))
	}

	@objc private func openJoin() { session.showJoin() }

	@objc func closeEditor() { onClose?() }

	var controlColor = ControlColor.teal {
		didSet { if oldValue != controlColor { applyColors() } }
	}

	private func applyColors() {
		backgroundColor = UIColor(EditorTheme.surface)
		cursor.backgroundColor = UIColor(EditorTheme.playhead).resolvedColor(with: traitCollection).cgColor
		rangeTrack.backgroundColor = UIColor(EditorTheme.surface).resolvedColor(with: traitCollection).cgColor
		selection.backgroundColor = UIColor(controlColor.accent).resolvedColor(with: traitCollection).cgColor
		rangeStart.backgroundColor = selection.backgroundColor
		rangeEnd.backgroundColor = selection.backgroundColor
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		if bounds.size != previousSize {
			for gesture in gestureRecognizers ?? [] where gesture.state == .began || gesture.state == .changed || gesture.numberOfTouches > 0 {
				gesture.isEnabled = false
				gesture.isEnabled = true
			}
			previousSize = bounds.size
		}
		updatePosition()
	}

	func updatePosition(at time: CMTime? = nil) {
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		video.frame = bounds
		if onClose != nil {
			visualStatus.update(name: session.title, position: time ?? session.position, duration: session.duration,
				markIn: session.state.markIn, markOut: session.state.markOut, rate: session.rate,
				color: controlColor, format: { session.timecode($0, format: format) })
			visualStatus.place(in: bounds)
		}
		func x(_ time: CMTime) -> CGFloat { bounds.width * CGFloat(time.seconds / session.duration.seconds) }
		cursor.frame = CGRect(x: min(max(0, bounds.width - 3), x(time ?? session.position)), y: 0, width: 3, height: bounds.height)
		if let range = session.selection {
			rangeTrack.frame = CGRect(x: 0, y: bounds.height - 14, width: bounds.width, height: 14)
			let left = x(range.start)
			let right = x(range.end)
			selection.frame = CGRect(x: left, y: bounds.height - 6, width: right - left, height: 4)
			rangeStart.frame = CGRect(x: left, y: bounds.height - 12, width: 3, height: 10)
			rangeEnd.frame = CGRect(x: max(left, right - 3), y: bounds.height - 12, width: 3, height: 10)
		} else {
			for layer in [rangeTrack, selection, rangeStart, rangeEnd] { layer.frame = .zero }
		}
		CATransaction.commit()
	}

	@objc func scrub(_ hold: UILongPressGestureRecognizer) {
		let x = hold.location(in: self).x
		func target() -> CMTime {
			scrubbing.time(at: x, width: bounds.width, startX: scrubStartX, origin: origin, duration: session.duration)
		}
		switch hold.state {
		case .began:
			let generation = session.beginScrub()
			scrubGeneration = generation
			scrubStartX = x
			origin = session.position
			session.scrub(to: target(), generation: generation, initial: true)
		case .changed:
			guard let generation = scrubGeneration else { return }
			session.scrub(to: target(), generation: generation)
		case .ended:
			guard let generation = scrubGeneration else { return }
			session.endScrub(at: target(), generation: generation)
			scrubGeneration = nil
		case .cancelled, .failed:
			if let generation = scrubGeneration {
				session.endScrub(at: session.position, generation: generation)
				scrubGeneration = nil
			}
		default: break
		}
	}

	@objc func swipe(_ gesture: UISwipeGestureRecognizer) {
		let right = gesture.direction == .right
		switch gesture.numberOfTouchesRequired {
		case 1:
			switch gesture.direction {
			case .left: session.step(-1)
			case .right: session.step(1)
			case .down: session.mark(true, toggleAtPlayhead: true)
			case .up: session.mark(false, toggleAtPlayhead: true)
			default: break
			}
		case 2:
			if gesture.direction == .down { session.delete(session.selection, spoken: true) }
			else { session.shuttle(right ? 1 : -1) }
		case 3:
			if gesture.direction == .down { session.undo() }
			else if gesture.direction == .up { session.redo() }
			else { session.navigate(right, spoken: true) }
		case 4:
			switch gesture.direction {
			case .left, .right: session.trim(head: right, spoken: true)
			case .down: projectActions?.append()
			case .up where projectActions != nil: session.stop(); session.choosingPlacement = true
			default: break
			}
		default: break
		}
	}

	@objc func toggle() { session.toggle() }
	override func accessibilityPerformMagicTap() -> Bool { toggle(); return true }
}

// Read-only feedback inside the existing gesture surface. The parent remains
// the sole Direct Touch accessibility element and owns all gesture recognizers.
final class DirectTouchVisualStatus: UIView {
	private let nameLabel = UILabel()
	private let stateLabel = UILabel()
	private let timeLabel = UILabel()
	private let inLabel = UILabel()
	private let outLabel = UILabel()
	private let stack = UIStackView()
	private let header = UIStackView()
	private let markers = UIStackView()
	private let rail = UIView()
	private let selection = CALayer()
	private let playhead = CALayer()
	private let inTick = CALayer()
	private let outTick = CALayer()
	private var position: CGFloat = 0
	private var inPosition: CGFloat?
	private var outPosition: CGFloat?
	private var color = ControlColor.teal
	private var compact = false
	private var currentTime = ""
	private var totalTime = ""

	override init(frame: CGRect) {
		super.init(frame: frame)
		isUserInteractionEnabled = false
		isAccessibilityElement = false
		accessibilityElementsHidden = true
		layer.cornerRadius = 12
		layer.cornerCurve = .continuous
		layer.borderWidth = 1
		for label in [nameLabel, stateLabel, timeLabel, inLabel, outLabel] {
			label.adjustsFontForContentSizeCategory = false
			label.numberOfLines = 0
		}
		nameLabel.font = .preferredFont(forTextStyle: .headline)
		stateLabel.font = .preferredFont(forTextStyle: .subheadline)
		stateLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
		nameLabel.lineBreakMode = .byTruncatingMiddle
		nameLabel.numberOfLines = 2
		for label in [inLabel, outLabel] { label.font = .preferredFont(forTextStyle: .caption1) }
		header.spacing = 12
		header.addArrangedSubview(nameLabel)
		header.addArrangedSubview(stateLabel)
		markers.spacing = 12
		markers.distribution = .fillEqually
		markers.addArrangedSubview(inLabel)
		markers.addArrangedSubview(outLabel)
		stack.axis = .vertical
		stack.spacing = 8
		for view in [header, timeLabel, rail, markers] { stack.addArrangedSubview(view) }
		addSubview(stack)
		stack.translatesAutoresizingMaskIntoConstraints = false
		NSLayoutConstraint.activate([
			stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
			stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
			stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
			stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
			rail.heightAnchor.constraint(equalToConstant: 10)
		])
		for layer in [selection, inTick, outTick, playhead] { rail.layer.addSublayer(layer) }
		registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self, UITraitPreferredContentSizeCategory.self]) { (view: DirectTouchVisualStatus, _: UITraitCollection) in
			view.refreshStyle()
			view.superview?.setNeedsLayout()
		}
		refreshStyle()
	}

	required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

	func update(name: String, position: CMTime, duration: CMTime, markIn: CMTime?, markOut: CMTime?, rate: Double,
		color: ControlColor, format: (CMTime) -> String) {
		let colorChanged = self.color != color
		self.color = color
		nameLabel.text = name
		stateLabel.text = rate == 0 ? "Paused" : rate == 1 ? "Playing" : (rate < 0 ? "Rewind " : "Forward ") + abs(rate).formatted() + "x"
		currentTime = format(position)
		totalTime = format(duration)
		timeLabel.text = currentTime + (traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? "\nof " : " / ") + totalTime
		inLabel.text = "In: " + (markIn.map(format) ?? "Not set")
		outLabel.text = "Out: " + (markOut.map(format) ?? "Not set")
		func fraction(_ time: CMTime) -> CGFloat {
			guard duration.isNumeric, duration.seconds > 0, time.isNumeric else { return 0 }
			return CGFloat(min(1, max(0, time.seconds / duration.seconds)))
		}
		self.position = fraction(position)
		inPosition = markIn.map(fraction)
		outPosition = markOut.map(fraction)
		if colorChanged { refreshStyle() }
		setNeedsLayout()
	}

	func place(in bounds: CGRect) {
		let wide = bounds.width > bounds.height * 1.4
		if compact != wide { compact = wide; refreshStyle() }
		let width = min(max(0, bounds.width - 24), wide ? 360 : 560)
		let largeText = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		header.axis = largeText && !wide ? .vertical : .horizontal
		stateLabel.textAlignment = header.axis == .horizontal ? .right : .left
		nameLabel.numberOfLines = wide ? 1 : 2
		markers.axis = width < 300 || (largeText && !wide) ? .vertical : .horizontal
		markers.distribution = markers.axis == .horizontal ? .fillEqually : .fill
		let height = systemLayoutSizeFitting(CGSize(width: width, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel).height
		frame = CGRect(x: wide ? bounds.minX + 12 : bounds.midX - width / 2, y: bounds.minY + 12, width: width, height: height)
	}

	private func refreshStyle() {
		backgroundColor = UIColor(EditorTheme.surface)
		layer.borderColor = UIColor(EditorTheme.controlOutline).resolvedColor(with: traitCollection).withAlphaComponent(traitCollection.accessibilityContrast == .high ? 1 : 0.35).cgColor
		nameLabel.textColor = .label
		stateLabel.textColor = UIColor(color.accent)
		timeLabel.textColor = .label
		inLabel.textColor = .label
		outLabel.textColor = .label
		// This passive HUD scales within a bounded size so the picture and gesture
		// workspace remain visible, including in compact landscape layouts.
		func scaled(_ style: UIFont.TextStyle, size: CGFloat, maximum: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
			UIFontMetrics(forTextStyle: style).scaledFont(for: .systemFont(ofSize: size, weight: weight), maximumPointSize: maximum, compatibleWith: traitCollection)
		}
		nameLabel.font = scaled(.headline, size: 17, maximum: compact ? 24 : 28, weight: .semibold)
		stateLabel.font = scaled(.subheadline, size: 15, maximum: compact ? 20 : 24)
		for label in [inLabel, outLabel] { label.font = scaled(.caption1, size: 12, maximum: compact ? 18 : 22) }
		let font = scaled(.body, size: 17, maximum: compact ? 22 : 26, weight: .medium)
		timeLabel.font = .monospacedDigitSystemFont(ofSize: font.pointSize, weight: .medium)
		timeLabel.text = currentTime + (traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? "\nof " : " / ") + totalTime
		rail.backgroundColor = UIColor.separator
		selection.backgroundColor = UIColor(color.selection).resolvedColor(with: traitCollection).cgColor
		for tick in [inTick, outTick] { tick.backgroundColor = UIColor(color.accent).resolvedColor(with: traitCollection).cgColor }
		playhead.backgroundColor = UIColor(EditorTheme.playhead).resolvedColor(with: traitCollection).cgColor
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		CATransaction.begin()
		CATransaction.setDisableActions(true)
		let width = rail.bounds.width
		playhead.frame = CGRect(x: max(0, width - 3) * position, y: -2, width: 3, height: 14)
		inTick.isHidden = inPosition == nil
		outTick.isHidden = outPosition == nil
		if let value = inPosition { inTick.frame = CGRect(x: max(0, width - 3) * value, y: 0, width: 3, height: 10) }
		if let value = outPosition { outTick.frame = CGRect(x: max(0, width - 3) * value, y: 0, width: 3, height: 10) }
		if let start = inPosition, let end = outPosition, end > start {
			selection.frame = CGRect(x: width * start, y: 0, width: width * (end - start), height: 10)
		} else { selection.frame = .zero }
		CATransaction.commit()
	}
}
