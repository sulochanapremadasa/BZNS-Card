//
//  ZoomableLiveTextImage.swift
//  BZNS Card
//

import SwiftUI
import UIKit
import VisionKit

/// A pinch-to-zoom image with native Live Text (tap phone numbers, emails, URLs).
/// Also reports taps (outside of text) and horizontal pans so the parent can flip the card.
struct ZoomableLiveTextImage: UIViewRepresentable {
    let image: UIImage
    var onTap: () -> Void = {}
    var onPanChanged: (CGFloat) -> Void = { _ in }
    var onPanEnded: (_ translation: CGFloat, _ velocity: CGFloat) -> Void = { _, _ in }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> ZoomingScrollView {
        let scrollView = ZoomingScrollView()
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 5
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.delegate = context.coordinator

        let imageView = scrollView.imageView
        imageView.image = image

        let coordinator = context.coordinator
        coordinator.scrollView = scrollView

        if ImageAnalyzer.isSupported {
            let interaction = ImageAnalysisInteraction()
            interaction.preferredInteractionTypes = .automatic
            interaction.allowLongPressForDataDetectorsInTextMode = true
            imageView.addInteraction(interaction)
            coordinator.interaction = interaction
            coordinator.analyze(image)
        }

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = coordinator
        scrollView.addGestureRecognizer(tap)
        coordinator.tapRecognizer = tap

        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.delegate = coordinator
        scrollView.addGestureRecognizer(pan)
        coordinator.panRecognizer = pan

        return scrollView
    }

    func updateUIView(_ scrollView: ZoomingScrollView, context: Context) {
        context.coordinator.parent = self
        if scrollView.imageView.image !== image {
            scrollView.imageView.image = image
            scrollView.setZoomScale(1, animated: false)
            context.coordinator.analyze(image)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        var parent: ZoomableLiveTextImage
        weak var scrollView: ZoomingScrollView?
        var interaction: ImageAnalysisInteraction?
        weak var tapRecognizer: UITapGestureRecognizer?
        weak var panRecognizer: UIPanGestureRecognizer?
        private var analysisTask: Task<Void, Never>?

        private static let analyzer = ImageAnalyzer()

        init(parent: ZoomableLiveTextImage) {
            self.parent = parent
        }

        func analyze(_ image: UIImage) {
            guard let interaction else { return }
            analysisTask?.cancel()
            interaction.analysis = nil
            analysisTask = Task {
                let configuration = ImageAnalyzer.Configuration([.text, .machineReadableCode])
                guard let analysis = try? await Self.analyzer.analyze(image, configuration: configuration),
                      !Task.isCancelled else { return }
                interaction.analysis = analysis
                interaction.preferredInteractionTypes = .automatic
            }
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? ZoomingScrollView)?.imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ZoomingScrollView)?.centerImage()
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView else { return }
            if scrollView.zoomScale > 1.01 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                parent.onTap()
            }
        }

        @objc func handlePan(_ recognizer: UIPanGestureRecognizer) {
            let translation = recognizer.translation(in: recognizer.view).x
            switch recognizer.state {
            case .changed:
                parent.onPanChanged(translation)
            case .ended, .cancelled, .failed:
                parent.onPanEnded(translation, recognizer.velocity(in: recognizer.view).x)
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let scrollView else { return false }
            if recognizer === panRecognizer {
                // Only flip when not zoomed, and only for mostly-horizontal swipes.
                guard scrollView.zoomScale <= 1.01, let pan = recognizer as? UIPanGestureRecognizer else { return false }
                let velocity = pan.velocity(in: scrollView)
                return abs(velocity.x) > abs(velocity.y)
            }
            if recognizer === tapRecognizer, let interaction {
                // Let Live Text handle taps on text, links and phone numbers.
                let point = recognizer.location(in: scrollView.imageView)
                return !interaction.hasInteractiveItem(at: point) && !interaction.hasActiveTextSelection
            }
            return true
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            gestureRecognizer === panRecognizer
        }
    }
}

/// Keeps the image view sized to the bounds at 1× and centered while zoomed.
final class ZoomingScrollView: UIScrollView {
    let imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = true
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(imageView)
        contentInsetAdjustmentBehavior = .never
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale <= minimumZoomScale {
            imageView.frame = bounds
            contentSize = bounds.size
            imageView.setNeedsLayout()
        }
        centerImage()
    }

    func centerImage() {
        let offsetX = max((bounds.width - contentSize.width) / 2, 0)
        let offsetY = max((bounds.height - contentSize.height) / 2, 0)
        imageView.center = CGPoint(x: contentSize.width / 2 + offsetX, y: contentSize.height / 2 + offsetY)
    }
}
