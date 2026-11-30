//
//  ScannerModel.swift
//  BZNS Card
//

import UIKit
import Observation

enum ScanMode: Hashable {
    /// Front, then optionally back.
    case bothSides
    /// Retake or add a single side.
    case single(CardSide)
}

/// Drives the dual-sided scanner: steadiness detection, auto-capture and step progression.
@Observable
final class ScannerModel {
    enum CameraState { case starting, running, denied, unavailable }

    let mode: ScanMode
    let camera = CameraController()

    private(set) var cameraState: CameraState = .starting
    private(set) var step: CardSide
    private(set) var quad: CardQuad?
    private(set) var lockProgress: Double = 0
    private(set) var isProcessing = false
    private(set) var capturedFront: UIImage?
    private(set) var captureCount = 0
    private(set) var result: CapturedCard?

    var isLocked: Bool { lockProgress >= 1 }
    var showsNoBackButton: Bool { mode == .bothSides && step == .back }

    var stepTitle: String {
        switch mode {
        case .bothSides: step == .front ? "1 of 2: Front Side" : "2 of 2: Back Side"
        case .single(let side): "\(side.title) Side"
        }
    }

    var hint: String {
        if isProcessing { return "Straightening…" }
        if quad == nil { return "Place the card on a contrasting surface" }
        return isLocked ? "Hold still" : "Hold steady to capture"
    }

    // Steadiness tracking
    private var stableSince: Date?
    private var anchorQuad: CardQuad?
    private var cooldownUntil = Date.distantPast
    private static let driftTolerance: CGFloat = 0.018
    private static let steadyDuration: TimeInterval = 0.7

    init(mode: ScanMode) {
        self.mode = mode
        if case .single(let side) = mode {
            step = side
        } else {
            step = .front
        }
    }

    func start() async {
        camera.onQuadDetected = { [weak self] quad in self?.handle(quad) }
        switch await camera.configure() {
        case .ready:
            camera.start()
            cameraState = .running
        case .denied:
            cameraState = .denied
        case .unavailable:
            cameraState = .unavailable
        }
    }

    func stop() {
        camera.stop()
    }

    private func handle(_ newQuad: CardQuad?) {
        quad = newQuad
        guard !isProcessing, Date() > cooldownUntil, let newQuad else {
            resetSteadiness()
            return
        }

        if let anchorQuad, newQuad.maxDrift(from: anchorQuad) < Self.driftTolerance, let stableSince {
            lockProgress = min(1, Date().timeIntervalSince(stableSince) / Self.steadyDuration)
            if isLocked {
                Task { await shutter() }
            }
        } else {
            anchorQuad = newQuad
            stableSince = Date()
            lockProgress = 0
        }
    }

    private func resetSteadiness() {
        anchorQuad = nil
        stableSince = nil
        lockProgress = 0
    }

    /// Manual shutter and auto-capture both land here.
    func shutter() async {
        guard !isProcessing, cameraState == .running else { return }
        isProcessing = true
        captureCount += 1
        guard let photo = await camera.capturePhoto() else {
            isProcessing = false
            resetSteadiness()
            return
        }
        await accept(photo)
    }

    func importPhoto(_ image: UIImage) async {
        guard !isProcessing else { return }
        isProcessing = true
        await accept(image)
    }

    private func accept(_ image: UIImage) async {
        let cropped = await PerspectiveCropper.detectAndCrop(image)
        isProcessing = false
        resetSteadiness()

        switch mode {
        case .single:
            result = CapturedCard(front: cropped)
        case .bothSides where step == .front:
            capturedFront = cropped
            step = .back
            // Give people time to flip the card before auto-capture re-arms.
            cooldownUntil = Date().addingTimeInterval(1.8)
        case .bothSides:
            if let capturedFront {
                result = CapturedCard(front: capturedFront, back: cropped)
            }
        }
    }

    /// "No Back / Done" on step 2.
    func finishWithoutBack() {
        guard let capturedFront else { return }
        result = CapturedCard(front: capturedFront, back: nil)
    }
}
