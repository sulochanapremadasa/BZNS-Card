//
//  CameraPreviewView.swift
//  BZNS Card
//

import SwiftUI
import AVFoundation

/// Live camera feed with an animated bounding-box overlay that locks onto the card.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    let quad: CardQuad?
    let isLocked: Bool

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.update(quad: quad, isLocked: isLocked)
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        private let quadLayer: CAShapeLayer = {
            let shape = CAShapeLayer()
            shape.lineWidth = 3
            shape.lineJoin = .round
            shape.fillColor = UIColor.white.withAlphaComponent(0.12).cgColor
            shape.strokeColor = UIColor.white.cgColor
            shape.shadowColor = UIColor.black.cgColor
            shape.shadowOpacity = 0.35
            shape.shadowRadius = 4
            shape.shadowOffset = .zero
            return shape
        }()

        private var lastQuad: CardQuad?
        private var lastLocked = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            layer.addSublayer(quadLayer)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func layoutSubviews() {
            super.layoutSubviews()
            quadLayer.frame = bounds
            redraw(animated: false)
        }

        func update(quad: CardQuad?, isLocked: Bool) {
            guard quad != lastQuad || isLocked != lastLocked else { return }
            lastQuad = quad
            lastLocked = isLocked
            redraw(animated: true)
        }

        private func redraw(animated: Bool) {
            CATransaction.begin()
            CATransaction.setAnimationDuration(animated ? 0.12 : 0)
            CATransaction.setDisableActions(!animated)

            guard let quad = lastQuad else {
                quadLayer.opacity = 0
                CATransaction.commit()
                return
            }

            let points = quad.corners.map(layerPoint)
            let path = UIBezierPath()
            path.move(to: points[0])
            points.dropFirst().forEach { path.addLine(to: $0) }
            path.close()

            quadLayer.path = path.cgPath
            quadLayer.opacity = 1
            let tint = lastLocked ? UIColor.systemGreen : UIColor.white
            quadLayer.strokeColor = tint.cgColor
            quadLayer.fillColor = tint.withAlphaComponent(lastLocked ? 0.18 : 0.1).cgColor
            CATransaction.commit()
        }

        /// Upright Vision point → sensor ("capture device") point → layer point.
        /// For a portrait back camera: device = (1 − y, 1 − x).
        private func layerPoint(_ point: CGPoint) -> CGPoint {
            previewLayer.layerPointConverted(fromCaptureDevicePoint: CGPoint(x: 1 - point.y, y: 1 - point.x))
        }
    }
}
