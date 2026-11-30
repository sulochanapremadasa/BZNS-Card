//
//  OnboardingView.swift
//  BZNS Card
//

import SwiftUI

/// First-launch walkthrough: scan, find and follow up.
/// Shown once; completion is persisted with `@AppStorage("hasCompletedOnboarding")`.
struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page: OnboardingPage = .welcome

    var body: some View {
        ZStack {
            AuroraBackground()

            VStack(spacing: 0) {
                topBar

                TabView(selection: $page) {
                    ForEach(OnboardingPage.allCases) { item in
                        OnboardingPageView(page: item)
                            .tag(item)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                bottomControls
            }
        }
    }

    // MARK: - Chrome

    private var topBar: some View {
        HStack {
            Spacer()
            Button("Skip", action: onFinish)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .opacity(page.isLast ? 0 : 1)
                .disabled(page.isLast)
        }
        .padding(.top, 4)
    }

    private var bottomControls: some View {
        VStack(spacing: 22) {
            PageDots(count: OnboardingPage.allCases.count, current: page.rawValue)

            Button(action: advance) {
                Text(page.isLast ? "Get Started" : "Continue")
                    .font(.headline)
                    .frame(maxWidth: 320)
                    .padding(.vertical, 8)
                    .contentTransition(.opacity)
            }
            .adaptiveGlassButtonStyle(prominent: true)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 24)
    }

    private func advance() {
        if let next = page.next {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { page = next }
        } else {
            onFinish()
        }
    }
}

// MARK: - Pages

private enum OnboardingPage: Int, CaseIterable, Identifiable {
    case welcome, scan, find, followUp

    var id: Int { rawValue }
    var isLast: Bool { self == Self.allCases.last }
    var next: OnboardingPage? { OnboardingPage(rawValue: rawValue + 1) }

    var eyebrow: LocalizedStringKey {
        switch self {
        case .welcome: "BZNS CARD"
        case .scan: "SCAN IT. SAVE IT."
        case .find: "FIND IT LATER"
        case .followUp: "FOLLOW UP IN A TAP"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Contacts you can actually find"
        case .scan: "Scan a card in seconds"
        case .find: "Search what you remember"
        case .followUp: "Call, text or WhatsApp"
        }
    }

    var message: LocalizedStringKey {
        switch self {
        case .welcome:
            "Turn the business cards you collect into a digital card wallet. Scan after a meeting, add a note, and follow up when you're ready."
        case .scan:
            "Capture the front, or both sides to keep the full card. Text is read on your iPhone, and your cards are stored on this device."
        case .find:
            "Search by name, company, notes or any text printed on the card. Tag cards as Clients, Suppliers or Conference Leads, and star favorites."
        case .followUp:
            "Reach out right from a saved card, or save its details to the Contacts app."
        }
    }
}

private struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                illustration
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                VStack(spacing: 10) {
                    Text(page.eyebrow)
                        .font(.caption.weight(.bold))
                        .tracking(1.6)
                        .foregroundStyle(Theme.highlight)
                    Text(page.title)
                        .font(.system(.title, design: .serif, weight: .bold))
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    Text(page.message)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 28)
            }
            .padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private var illustration: some View {
        switch page {
        case .welcome: WelcomeIllustration()
        case .scan: ScanIllustration()
        case .find: FindIllustration()
        case .followUp: FollowUpIllustration()
        }
    }
}

// MARK: - Illustrations

/// A fanned stack of wood-toned cards, echoing the empty wallet.
private struct WelcomeIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fanned = false

    var body: some View {
        ZStack {
            MockCard(name: "Maya Chen", title: "Design Lead", company: "Northwind Studio", wood: Theme.woodPairs[2])
                .rotationEffect(.degrees(fanned ? -14 : -6))
                .offset(x: fanned ? -36 : -12, y: 18)
            MockCard(name: "Leo Hart", title: "Account Manager", company: "Harbor Supply Co.", wood: Theme.woodPairs[1])
                .rotationEffect(.degrees(fanned ? 12 : 5))
                .offset(x: fanned ? 36 : 12, y: 6)
            MockCard(name: "Sam Rivera", title: "Founder", company: "Teak & Co.", wood: Theme.woodPairs[0])
                .rotationEffect(.degrees(-2))
                .offset(y: -8)
        }
        .onAppear {
            guard !reduceMotion else { fanned = true; return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.15)) { fanned = true }
        }
    }
}

/// A card framed by viewfinder corners with a sweeping scan line and recognized-text chips.
private struct ScanIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep = false

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                MockCard(name: "Sam Rivera", title: "Founder", company: "Teak & Co.", wood: Theme.woodPairs[0])
                    .overlay {
                        // Scan line sweeping top to bottom over the card.
                        GeometryReader { proxy in
                            LinearGradient(
                                colors: [Theme.highlight.opacity(0), Theme.highlight.opacity(0.7), Theme.highlight.opacity(0)],
                                startPoint: .top, endPoint: .bottom
                            )
                            .frame(height: 28)
                            .offset(y: sweep ? proxy.size.height - 14 : -14)
                        }
                        .clipShape(.rect(cornerRadius: 14))
                        .opacity(reduceMotion ? 0 : 1)
                    }

                ViewfinderCorners()
                    .stroke(Theme.highlight, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                    .frame(width: 280, height: 180)
            }

            HStack(spacing: 8) {
                Chip(text: "Front", systemImage: "rectangle.portrait.on.rectangle.portrait", filled: true)
                Chip(text: "Back", systemImage: "arrow.trianglehead.2.clockwise.rotate.90")
                Chip(text: "On device", systemImage: "lock.fill")
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { sweep = true }
        }
    }
}

/// A search field, tag pills and matching rows.
private struct FindIllustration: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                Text(verbatim: "harbor")
                Rectangle()
                    .fill(Theme.accent)
                    .frame(width: 2, height: 18)
                Spacer()
            }
            .font(.body)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .adaptiveGlass(in: .capsule)

            HStack(spacing: 8) {
                Chip(text: "Favorites", systemImage: "star.fill", tint: Theme.warm)
                Chip(text: "Clients", systemImage: "tag.fill", filled: true)
                Chip(text: "Suppliers", systemImage: "tag")
            }

            VStack(spacing: 0) {
                MockRow(name: "Leo Hart", detail: "Harbor Supply Co.", isFavorite: true)
                Divider().padding(.leading, 64)
                MockRow(name: "Ana Ruiz", detail: "Met at Harbor Expo")
            }
            .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
        }
        .frame(maxWidth: 340)
        .padding(.horizontal, 24)
    }
}

/// A saved card's quick actions: Call, Messages, WhatsApp and Contacts.
private struct FollowUpIllustration: View {
    var body: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                MockRow(name: "Leo Hart", detail: "Account Manager · Harbor Supply Co.")
                HStack(spacing: 8) {
                    Image(systemName: "note.text")
                    Text("Met at Harbor Expo. Follow up on pricing.")
                        .lineLimit(2)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.highlight.opacity(0.12), in: .rect(cornerRadius: 12))
            }
            .padding(16)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 6)

            HStack(spacing: 0) {
                ActionBubble(title: "Call", tint: Theme.call) {
                    Image(systemName: "phone.fill")
                }
                ActionBubble(title: "Messages", tint: Theme.accent) {
                    Image(systemName: "message.fill")
                }
                ActionBubble(title: "WhatsApp", tint: .primary.opacity(0.5)) {
                    Image("whatsapp-symbol-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                ActionBubble(title: "Contacts", tint: Theme.highlight) {
                    Image(systemName: "person.crop.circle.badge.plus")
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 6)
            .adaptiveGlass(in: .rect(cornerRadius: 28))
        }
        .frame(maxWidth: 340)
        .padding(.horizontal, 24)
    }
}

// MARK: - Building blocks

/// A stylized business card face in the shared wood palette.
private struct MockCard: View {
    let name: String
    let title: String
    let company: String
    let wood: (Color, Color)

    private let cream = Color(hex: 0xF7E8D4)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(company.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(1.2)
                Spacer()
                Image(systemName: "person.text.rectangle")
                    .font(.caption)
            }
            .opacity(0.8)

            Spacer()

            Text(name)
                .font(.system(.title3, design: .serif, weight: .semibold))
            Text(title)
                .font(.caption)
                .opacity(0.8)

            HStack(spacing: 6) {
                ForEach([56.0, 84.0, 40.0], id: \.self) { width in
                    Capsule().fill(cream.opacity(0.35)).frame(width: width, height: 4)
                }
            }
            .padding(.top, 10)
        }
        .foregroundStyle(cream)
        .padding(18)
        .frame(width: 260, height: 160)
        .background(
            LinearGradient(colors: [wood.0, wood.1], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 14)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.12))
        }
        .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
    }
}

/// A wallet list row: monogram avatar, name and detail.
private struct MockRow: View {
    let name: String
    let detail: String
    var isFavorite = false

    private var initials: String {
        name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(initials)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Theme.avatarGradient(for: name), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if isFavorite {
                Image(systemName: "star.fill")
                    .foregroundStyle(Theme.warm)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

/// A small capsule label, used for scan sides and tag filters.
private struct Chip: View {
    let text: LocalizedStringKey
    let systemImage: String
    var filled = false
    var tint: Color = Theme.accent

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(filled ? AnyShapeStyle(.white) : AnyShapeStyle(tint))
            .background(filled ? tint : tint.opacity(0.14), in: .capsule)
    }
}

/// A round tinted action with a caption, mirroring the list row's quick contact buttons.
private struct ActionBubble<Icon: View>: View {
    let title: LocalizedStringKey
    let tint: Color
    @ViewBuilder let icon: Icon

    var body: some View {
        VStack(spacing: 6) {
            icon
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 48, height: 48)
                .background(tint.opacity(0.14), in: .circle)
            Text(title)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Four L-shaped corner brackets, like the scanner's viewfinder.
private struct ViewfinderCorners: Shape {
    var length: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let r = rect
        // Top-left
        path.move(to: CGPoint(x: r.minX, y: r.minY + length))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY))
        path.addLine(to: CGPoint(x: r.minX + length, y: r.minY))
        // Top-right
        path.move(to: CGPoint(x: r.maxX - length, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + length))
        // Bottom-right
        path.move(to: CGPoint(x: r.maxX, y: r.maxY - length))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.maxX - length, y: r.maxY))
        // Bottom-left
        path.move(to: CGPoint(x: r.minX + length, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.maxY - length))
        return path
    }
}

/// Page indicator: the current page stretches into a walnut capsule.
private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Color.primary.opacity(0.18)))
                    .frame(width: index == current ? 24 : 8, height: 8)
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: current)
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}

#Preview {
    OnboardingView(onFinish: {})
}
