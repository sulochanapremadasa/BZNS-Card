//
//  AdaptiveGlass.swift
//  BZNS Card
//

import SwiftUI

// Liquid Glass is iOS 26+. These wrappers use it when available and fall back to
// system materials and bordered button styles on iOS 18–25.

extension View {
    /// Liquid Glass behind the view on iOS 26+, `.ultraThinMaterial` (plus optional tint) earlier.
    @ViewBuilder
    func adaptiveGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint { shape.fill(tint) }
                }
            }
        }
    }

    /// `.glass` / `.glassProminent` on iOS 26+, `.bordered` / `.borderedProminent` earlier.
    @ViewBuilder
    func adaptiveGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else {
            if prominent {
                buttonStyle(.borderedProminent)
            } else {
                buttonStyle(.bordered)
            }
        }
    }

    /// Glass morph identity on iOS 26+; no-op earlier.
    @ViewBuilder
    func adaptiveGlassEffectID<ID: Hashable & Sendable>(_ id: ID, in namespace: Namespace.ID) -> some View {
        if #available(iOS 26.0, *) {
            glassEffectID(id, in: namespace)
        } else {
            self
        }
    }
}

/// `GlassEffectContainer` on iOS 26+, a pass-through earlier.
struct AdaptiveGlassContainer<Content: View>: View {
    var spacing: CGFloat?
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}
