//
//  CameraController.swift
//  BZNS Card
//

@preconcurrency import AVFoundation
import UIKit
import Vision

/// Owns the capture session. Video frames are analyzed off the main thread for card
/// rectangles; high-resolution stills come from the photo output.
nonisolated final class CameraController: NSObject, @unchecked Sendable {
    enum SetupResult: Sendable { case ready, denied, unavailable }

    let session = AVCaptureSession()

    /// Called on the main actor with the latest detected card (or `nil`).
    var onQuadDetected: (@MainActor @Sendable (CardQuad?) -> Void)?

    private let sessionQueue = DispatchQueue(label: "BZNSCard.camera.session")
    private let videoQueue = DispatchQueue(label: "BZNSCard.camera.video")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var isConfigured = false

    // Accessed only on `videoQueue`.
    private var lastAnalysis = Date.distantPast
    private let rectangleRequest = PerspectiveCropper.makeRectangleRequest()

    // Accessed only on `sessionQueue` / the photo delegate callback.
    private var photoContinuation: CheckedContinuation<UIImage?, Never>?

    func configure() async -> SetupResult {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { return .denied }
        default:
            return .denied
        }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else {
            return .unavailable
        }

        return await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                guard !isConfigured else {
                    continuation.resume(returning: .ready)
                    return
                }
                session.beginConfiguration()
                session.sessionPreset = .photo
                if session.canAddInput(input) { session.addInput(input) }
                if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }

                videoOutput.alwaysDiscardsLateVideoFrames = true
                videoOutput.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
                ]
                videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
                if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

                // Portrait stills so the captured photo matches what the user sees.
                if let connection = photoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                    connection.videoRotationAngle = 90
                }
                session.commitConfiguration()

                if (try? device.lockForConfiguration()) != nil {
                    if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
                    if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
                    device.isSubjectAreaChangeMonitoringEnabled = true
                    device.unlockForConfiguration()
                }
                isConfigured = true
                continuation.resume(returning: .ready)
            }
        }
    }

    func start() {
        sessionQueue.async { [self] in
            if isConfigured && !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        sessionQueue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func capturePhoto() async -> UIImage? {
        await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                guard session.isRunning, photoContinuation == nil else {
                    continuation.resume(returning: nil)
                    return
                }
                photoContinuation = continuation
                photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // ~10 analyses per second is plenty for a steady lock and keeps the device cool.
        let now = Date()
        guard now.timeIntervalSince(lastAnalysis) > 0.1,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalysis = now

        // Sensor buffers are landscape; `.right` makes Vision report upright portrait coordinates.
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right)
        try? handler.perform([rectangleRequest])
        let quad = rectangleRequest.results?.first.map(CardQuad.init)

        let callback = onQuadDetected
        Task { @MainActor in callback?(quad) }
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        sessionQueue.async { [self] in
            photoContinuation?.resume(returning: image)
            photoContinuation = nil
        }
    }
}
