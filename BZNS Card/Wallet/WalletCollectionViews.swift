//
//  WalletCollectionViews.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

enum WalletLayout: String {
    case stack, list
}

/// Apple Wallet-style overlapping cards showing the top third of each.
struct WalletStackView: View {
    let cards: [BusinessCard]
    let namespace: Namespace.ID

    @State private var cardWidth: CGFloat = 340

    var body: some View {
        let cardHeight = cardWidth / businessCardAspectRatio
        ScrollView {
            LazyVStack(spacing: -cardHeight * 0.64) {
                ForEach(cards) { card in
                    NavigationLink(value: card) {
                        CardThumbnailView(card: card)
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                    .matchedTransitionSource(id: card.id, in: namespace)
                    .contextMenu { CardContextMenu(card: card) }
                    .scrollTransition(.interactive, axis: .vertical) { content, phase in
                        content
                            .scaleEffect(phase.isIdentity ? 1 : 0.95)
                            .opacity(phase.isIdentity ? 1 : 0.85)
                    }
                }
            }
            .frame(maxWidth: 560)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, 110)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Long-press menu shared by the stack and list views.
struct CardContextMenu: View {
    let card: BusinessCard
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let url = card.phoneURL {
            Button("Call \(card.phoneNumber)", systemImage: "phone.fill") { openURL(url) }
        }
        if let url = card.whatsAppURL {
            Button { openURL(url) } label: {
                Label { Text("WhatsApp \(card.effectiveWhatsAppNumber)") } icon: { Image("whatsapp-symbol-logo") }
            }
        }
        Button(card.isFavorite ? "Remove Favorite" : "Favorite", systemImage: card.isFavorite ? "star.slash" : "star") {
            card.isFavorite.toggle()
        }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) {
            withAnimation { CardActions.delete(card, in: modelContext) }
        }
    }
}

extension BusinessCard {
    /// A `tel:` URL for the stored phone number, if any.
    var phoneURL: URL? {
        let digits = phoneNumber.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? nil : URL(string: "tel:\(digits)")
    }

    /// An `sms:` URL for the stored phone number, if any.
    var messageURL: URL? {
        let digits = phoneNumber.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? nil : URL(string: "sms:\(digits)")
    }

    /// The WhatsApp number, falling back to the phone number when none is set.
    var effectiveWhatsAppNumber: String {
        let number = whatsAppNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return number.isEmpty ? phoneNumber : number
    }

    /// A `wa.me` universal link: opens WhatsApp when installed, the web otherwise.
    var whatsAppURL: URL? {
        let digits = effectiveWhatsAppNumber.filter(\.isNumber)
        return digits.isEmpty ? nil : URL(string: "https://wa.me/\(digits)")
    }

    /// Up to two initials for monogram avatars.
    var initials: String {
        let words = displayName.split(whereSeparator: { $0.isWhitespace || $0 == "&" })
        let letters = words.prefix(2).compactMap(\.first).map { String($0).uppercased() }
        return letters.isEmpty ? "?" : letters.joined()
    }
}
