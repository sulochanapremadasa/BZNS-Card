//
//  CardThumbnailView.swift
//  BZNS Card
//

import SwiftUI

/// Standard business card proportions (3.5" × 2").
let businessCardAspectRatio: CGFloat = 1.75

/// A wallet cell: true card ratio, rounded corners, shadow and a two-sided badge.
struct CardThumbnailView: View {
    let card: BusinessCard

    var body: some View {
        StoredCardImage(card: card)
            .aspectRatio(businessCardAspectRatio, contentMode: .fit)
            .overlay(alignment: .topTrailing) {
                if card.hasBack {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.caption2.weight(.semibold))
                        .padding(6)
                        .adaptiveGlass(in: .circle)
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topLeading) {
                if card.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(.yellow)
                        .padding(6)
                        .adaptiveGlass(in: .circle)
                        .padding(8)
                        .accessibilityHidden(true)
                }
            }
            .cardChrome()
            .contentShape(.rect(cornerRadius: 12))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(card.displayName), business card\(card.hasBack ? ", two-sided" : "")")
            .accessibilityAddTraits(.isButton)
    }
}

/// Loads a downsampled image of the card's front from `CardImageStore` and
/// letterboxes it so portrait cards are never cropped.
struct StoredCardImage: View {
    let card: BusinessCard
    var maxPixelSize: Int = 900

    @State private var image: UIImage?

    var body: some View {
        LetterboxedImage(image: image)
            .task(id: card.frontImageFile) {
                let fileName = card.frontImageFile
                guard !fileName.isEmpty else { image = nil; return }
                card.restoreLocalImages()
                image = await CardImageStore.shared.loadThumbnail(named: fileName, maxPixelSize: maxPixelSize)
            }
    }
}

/// Aspect-fits an image over a soft, blurred fill of itself.
struct LetterboxedImage: View {
    let image: UIImage?

    var body: some View {
        // `Color` takes exactly the proposed size, so the fill layer can't inflate the layout.
        Color(.secondarySystemBackground)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 24)
                        .opacity(0.55)
                }
            }
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                }
            }
            .clipped()
    }
}

extension View {
    /// Rounded corners, hairline border and drop shadow so light cards read on any background.
    func cardChrome(cornerRadius: CGFloat = 12) -> some View {
        clipShape(.rect(cornerRadius: cornerRadius))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 4)
    }
}
