//
//  FlippableCardView.swift
//  BZNS Card
//

import SwiftUI

/// The hero card. Tap or swipe horizontally to rotate around the Y axis and reveal the back.
struct FlippableCardView: View {
    let card: BusinessCard
    /// Increment to flip programmatically (e.g. from the Flip button).
    let flipTrigger: Int
    @Binding var isShowingBack: Bool

    @State private var rotation: Double = 0
    @State private var dragRotation: Double = 0
    @State private var width: CGFloat = 300
    @State private var noBackBump = 0

    private var aspectRatio: CGFloat {
        card.isPortrait ? 1 / businessCardAspectRatio : businessCardAspectRatio
    }

    var body: some View {
        FlipEffect(angle: rotation + dragRotation) {
            CardFace(card: card, fileName: card.frontImageFile, onTap: tapFlip, onPanChanged: panChanged, onPanEnded: panEnded)
        } back: {
            CardFace(card: card, fileName: card.backImageFile, onTap: tapFlip, onPanChanged: panChanged, onPanEnded: panEnded)
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
        .sensoryFeedback(.impact(weight: .medium), trigger: isShowingBack)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.5), trigger: noBackBump)
        .onChange(of: flipTrigger) { flip(direction: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isShowingBack ? "Back of \(card.displayName)'s card" : "Front of \(card.displayName)'s card")
        .accessibilityAction(named: "Flip") { flip(direction: 1) }
    }

    private func tapFlip() { flip(direction: 1) }

    private func flip(direction: Double) {
        guard card.hasBack else {
            bumpNoBack()
            return
        }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
            rotation += 180 * direction
            dragRotation = 0
        }
        isShowingBack = FlipEffect<EmptyView, EmptyView>.showsBack(at: rotation)
    }

    private func panChanged(_ translation: CGFloat) {
        let degrees = Double(translation / width) * 180
        // Cards without a back resist the drag instead of flipping.
        dragRotation = card.hasBack ? max(-180, min(180, degrees)) : degrees * 0.12
    }

    private func panEnded(_ translation: CGFloat, _ velocity: CGFloat) {
        let shouldFlip = abs(translation) > width * 0.3 || abs(velocity) > 600
        if shouldFlip && card.hasBack {
            let direction: Double = (translation + velocity * 0.1) >= 0 ? 1 : -1
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                rotation += 180 * direction
                dragRotation = 0
            }
            isShowingBack = FlipEffect<EmptyView, EmptyView>.showsBack(at: rotation)
        } else {
            if shouldFlip { noBackBump += 1 }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { dragRotation = 0 }
        }
    }

    private func bumpNoBack() {
        noBackBump += 1
        withAnimation(.spring(response: 0.18, dampingFraction: 0.4)) { dragRotation = 12 }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.5).delay(0.12)) { dragRotation = 0 }
    }
}

/// Animatable so the front/back visibility swap happens exactly at 90° on every frame.
private struct FlipEffect<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    init(angle: Double, @ViewBuilder front: () -> Front, @ViewBuilder back: () -> Back) {
        self.angle = angle
        self.front = front()
        self.back = back()
    }

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    static func showsBack(at angle: Double) -> Bool {
        let normalized = (angle.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return normalized > 90 && normalized < 270
    }

    var body: some View {
        let showingBack = Self.showsBack(at: angle)
        ZStack {
            front
                .opacity(showingBack ? 0 : 1)
                .allowsHitTesting(!showingBack)
            back
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(showingBack ? 1 : 0)
                .allowsHitTesting(showingBack)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }
}

/// One side of the hero card at full resolution with zoom and Live Text.
private struct CardFace: View {
    let card: BusinessCard
    let fileName: String?
    let onTap: () -> Void
    let onPanChanged: (CGFloat) -> Void
    let onPanEnded: (CGFloat, CGFloat) -> Void

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(.secondarySystemBackground)
            if let image {
                ZoomableLiveTextImage(image: image, onTap: onTap, onPanChanged: onPanChanged, onPanEnded: onPanEnded)
            } else if fileName != nil {
                ProgressView()
            }
        }
        .cardChrome(cornerRadius: 16)
        .task(id: fileName) {
            guard let fileName else { image = nil; return }
            card.restoreLocalImages()
            // Show a quick thumbnail first, then swap in the full-resolution image.
            image = await CardImageStore.shared.loadThumbnail(named: fileName)
            if let full = await CardImageStore.shared.loadFullImage(named: fileName) { image = full }
        }
    }
}
