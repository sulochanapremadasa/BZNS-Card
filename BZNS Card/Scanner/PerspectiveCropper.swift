//
//  PerspectiveCropper.swift
//  BZNS Card
//

import UIKit
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

/// Four corners of a detected card in normalized, upright Vision coordinates (origin bottom-left).
nonisolated struct CardQuad: Sendable, Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    init(_ observation: VNRectangleObservation) {
        topLeft = observation.topLeft
        topRight = observation.topRight
        bottomRight = observation.bottomRight
        bottomLeft = observation.bottomLeft
    }

    var corners: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    /// Largest distance any corner moved, used to judge steadiness.
    func maxDrift(from other: CardQuad) -> CGFloat {
        zip(corners, other.corners).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? .infinity
    }
}

/// Detects the card's edges in a still image and dewarps it into a flat, cropped rectangle.
nonisolated enum PerspectiveCropper {
    private static let context = CIContext()

    static func makeRectangleRequest(minimumSize: Float = 0.2) -> VNDetectRectanglesRequest {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.3
        request.maximumAspectRatio = 1.0
        request.minimumSize = minimumSize
        request.quadratureTolerance = 20
        request.minimumConfidence = 0.6
        request.maximumObservations = 1
        return request
    }

    /// Returns the cropped card, or the upright original if no card edges were found.
    @concurrent static func detectAndCrop(_ image: UIImage) async -> UIImage {
        let upright = image.normalizedUp(maxDimension: 4000)
        guard let cgImage = upright.cgImage else { return upright }

        let request = makeRectangleRequest(minimumSize: 0.15)
        try? VNImageRequestHandler(cgImage: cgImage, orientation: .up).perform([request])

        guard let observation = request.results?.first,
              let cropped = crop(cgImage, to: CardQuad(observation)) else {
            return upright.normalizedUp(maxDimension: 2400)
        }
        return cropped.normalizedUp(maxDimension: 2400)
    }

    static func crop(_ cgImage: CGImage, to quad: CardQuad) -> UIImage? {
        let input = CIImage(cgImage: cgImage)
        let width = input.extent.width
        let height = input.extent.height
        // Core Image and Vision both use a bottom-left origin, so only scaling is needed.
        func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * width, y: p.y * height) }

        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = input
        filter.topLeft = point(quad.topLeft)
        filter.topRight = point(quad.topRight)
        filter.bottomRight = point(quad.bottomRight)
        filter.bottomLeft = point(quad.bottomLeft)

        guard let output = filter.outputImage,
              let result = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: result)
    }
}
