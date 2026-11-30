//
//  Theme.swift
//  BZNS Card
//

import SwiftUI
import UIKit

/// "Woodgrain" theme: dark walnut primary with a golden oak highlight, tuned for light and dark.
enum Theme {
    /// Primary brand color (also the asset-catalog AccentColor): walnut in light, teak in dark.
    static let accent = Color.accentColor
    /// Oak / maple highlight paired with the accent in gradients.
    static let highlight = Color(light: 0x9C6B3C, dark: 0xD9A066)
    /// Warm pop used sparingly (favorites, badges).
    static let warm = Color(light: 0xF59E0B, dark: 0xFBBF24)
    /// Call actions: burnt copper that sits apart from the walnut accent and gold star.
    static let call = Color(light: 0xB5562E, dark: 0xE08A5C)

    static let brandGradient = LinearGradient(
        colors: [accent, highlight],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    /// Elevated surface for rows and panels.
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)

    static let cornerRadius: CGFloat = 20

    /// Dark → light wood-tone pairs shared by avatars and the launch splash.
    static let woodPairs: [(Color, Color)] = [
        (Color(hex: 0x5C3A21), Color(hex: 0xA0703F)), // walnut → teak
        (Color(hex: 0x7B3F27), Color(hex: 0xC68B59)), // mahogany → oak
        (Color(hex: 0x3E2A1E), Color(hex: 0x8B5E3C)), // ebony → chestnut
        (Color(hex: 0x8A5A2B), Color(hex: 0xC9965F)), // cherry → maple
        (Color(hex: 0x6F4E37), Color(hex: 0xA8865F)), // coffee → birch
        (Color(hex: 0x4A3222), Color(hex: 0x9C7A54))  // dark oak → ash
    ]

    /// A stable two-color wood-tone gradient per name, used for monogram avatars.
    static func avatarGradient(for name: String) -> LinearGradient {
        // Deterministic hash (String.hashValue is randomized per launch).
        let seed = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        let pair = woodPairs[seed % woodPairs.count]
        return LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// User-selected appearance, persisted with `@AppStorage("appearance")`.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var systemImage: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    /// `nil` follows the device setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// A dynamic color that adapts to light and dark mode.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

/// Soft, slowly drifting aurora behind the wallet. Respects Reduce Motion.
struct AuroraBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate / 6
            let drift = Float(sin(t)) * 0.08
            let base = Color(uiColor: .systemGroupedBackground)
            let strength = colorScheme == .dark ? 0.28 : 0.16

            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5 + drift, 0.45 - drift], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    Theme.accent.opacity(strength), Theme.highlight.opacity(strength * 0.8), base,
                    base, Theme.accent.opacity(strength * 0.35), Theme.highlight.opacity(strength * 0.5),
                    base, base, base
                ]
            )
            .background(base)
        }
        .ignoresSafeArea()
    }
}

/// Springy press feedback for tappable cards and rows.
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
