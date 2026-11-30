//
//  SplashView.swift
//  BZNS Card
//

import SwiftUI

/// Branded launch splash: the card logo and app name over a slowly drifting woodgrain mesh.
/// Shown briefly on top of `ContentView` after the system launch screen (solid walnut) hands off.
struct SplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    /// Cream sampled from the logo's card face, so the name reads as part of the mark.
    private let cream = Color(hex: 0xF7E8D4)

    var body: some View {
        ZStack {
            WoodgrainBackground()

            VStack(spacing: 28) {
                Image(.launchScreenLogo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 220)
                    .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.86)

                Text("BZNS Card")
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(cream)
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                    .offset(y: appeared || reduceMotion ? 0 : 12)
            }
            .padding(32)
            .opacity(appeared ? 1 : 0)
            .accessibilityElement(children: .combine)
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) { appeared = true }
        }
    }
}

/// 3×3 mesh built from the shared wood palette: dark ebony/walnut at the top, warming to teak and oak below.
private struct WoodgrainBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let wood = Theme.woodPairs
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate / 2
            let drift = Float(sin(t)) * 0.06

            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5 + drift, 0.5 - drift], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    wood[2].0, wood[5].0, wood[0].0, // ebony, dark oak, walnut
                    wood[4].0, wood[0].0, wood[1].0, // coffee, walnut, mahogany
                    wood[3].0, wood[0].1, wood[1].1  // cherry, teak, oak
                ]
            )
        }
        .ignoresSafeArea()
    }
}

#Preview {
    SplashView()
}
