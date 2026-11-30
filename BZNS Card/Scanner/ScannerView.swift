//
//  ScannerView.swift
//  BZNS Card
//

import SwiftUI
import PhotosUI

/// Full-screen dual-sided scanner. Calls `onComplete` and dismisses itself when done.
struct ScannerView: View {
    let onComplete: (CapturedCard) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var model: ScannerModel
    @State private var photoItem: PhotosPickerItem?
    @Namespace private var glassNamespace

    init(mode: ScanMode, onComplete: @escaping (CapturedCard) -> Void) {
        self.onComplete = onComplete
        _model = State(initialValue: ScannerModel(mode: mode))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            cameraLayer
            if model.isProcessing {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .padding(24)
                    .adaptiveGlass(in: .rect(cornerRadius: 20))
            }
        }
        .overlay(alignment: .top) { topBar }
        .overlay(alignment: .bottom) { bottomBar }
        .statusBarHidden()
        .sensoryFeedback(.impact(weight: .heavy), trigger: model.captureCount)
        .sensoryFeedback(.success, trigger: model.step)
        .task { await model.start() }
        .onDisappear { model.stop() }
        .onChange(of: model.result?.id) {
            guard let result = model.result else { return }
            onComplete(result)
            dismiss()
        }
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            photoItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await model.importPhoto(image)
                }
            }
        }
    }

    // MARK: - Camera

    @ViewBuilder
    private var cameraLayer: some View {
        switch model.cameraState {
        case .starting:
            ProgressView().tint(.white)
        case .running:
            CameraPreviewView(session: model.camera.session, quad: model.quad, isLocked: model.isLocked)
                .ignoresSafeArea()
        case .denied:
            unavailableMessage(
                title: "Camera Access Needed",
                message: "Allow camera access in Settings to scan cards, or import a photo instead.",
                showsSettings: true
            )
        case .unavailable:
            unavailableMessage(
                title: "Camera Unavailable",
                message: "Import a photo of a card from your library instead.",
                showsSettings: false
            )
        }
    }

    private func unavailableMessage(title: String, message: String, showsSettings: Bool) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.badge.ellipsis")
                .font(.system(size: 48))
            Text(title).font(.title3.bold())
            Text(message)
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.75))
            if showsSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .adaptiveGlassButtonStyle()
            }
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Import from Photos", systemImage: "photo.on.rectangle")
            }
            .adaptiveGlassButtonStyle(prominent: true)
        }
        .foregroundStyle(.white)
        .padding(32)
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack {
            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .adaptiveGlassButtonStyle()
                .buttonBorderShape(.circle)

            Spacer()

            HStack(spacing: 8) {
                Image(systemName: model.step == .front ? "person.text.rectangle" : "rectangle.on.rectangle.angled")
                    .contentTransition(.symbolEffect(.replace))
                Text(model.stepTitle)
                    .contentTransition(.numericText())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .adaptiveGlass(in: .capsule, tint: model.step == .back ? .accentColor.opacity(0.5) : nil)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: model.step)

            Spacer()

            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 18) {
            HStack(alignment: .bottom) {
                if let front = model.capturedFront {
                    Image(uiImage: front)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 84)
                        .clipShape(.rect(cornerRadius: 6))
                        .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.6), lineWidth: 1) }
                        .shadow(radius: 6)
                        .transition(.scale(scale: 2.5, anchor: .center).combined(with: .opacity))
                        .accessibilityLabel("Captured front side")
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .animation(.spring(response: 0.5, dampingFraction: 0.75), value: model.capturedFront != nil)

            if model.cameraState == .running {
                Text(model.hint)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .adaptiveGlass(in: .capsule)
                    .animation(.default, value: model.hint)
            }

            AdaptiveGlassContainer(spacing: 30) {
                HStack {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.title3)
                            .frame(width: 56, height: 56)
                    }
                    .adaptiveGlassButtonStyle()
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("Import from Photos")

                    Spacer()
                    shutterButton
                    Spacer()

                    if model.showsNoBackButton {
                        Button {
                            model.finishWithoutBack()
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: "checkmark")
                                    .font(.headline)
                                Text("No Back")
                                    .font(.caption2.weight(.semibold))
                            }
                            .frame(width: 56, height: 56)
                        }
                        .adaptiveGlassButtonStyle(prominent: true)
                        .buttonBorderShape(.circle)
                        .adaptiveGlassEffectID("trailing", in: glassNamespace)
                        .accessibilityLabel("No back side, done")
                    } else {
                        Color.clear.frame(width: 56, height: 56)
                    }
                }
            }
            .padding(.horizontal, 28)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.showsNoBackButton)
        }
        .padding(.bottom, 24)
    }

    private var shutterButton: some View {
        Button {
            Task { await model.shutter() }
        } label: {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.35), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: model.lockProgress)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.1), value: model.lockProgress)
                Circle()
                    .fill(.white)
                    .padding(8)
                    .scaleEffect(model.isProcessing ? 0.85 : 1)
                    .animation(.spring(response: 0.25), value: model.isProcessing)
            }
            .frame(width: 80, height: 80)
        }
        .buttonStyle(.plain)
        .disabled(model.cameraState != .running || model.isProcessing)
        .opacity(model.cameraState == .running ? 1 : 0.4)
        .accessibilityLabel("Capture \(model.step.title.lowercased()) side")
    }
}
