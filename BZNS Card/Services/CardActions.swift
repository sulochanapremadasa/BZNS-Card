//
//  CardActions.swift
//  BZNS Card
//

import UIKit
import SwiftData

enum CardSide: String, CaseIterable, Identifiable {
    case front, back
    var id: String { rawValue }
    var title: String { self == .front ? "Front" : "Back" }
}

/// The raw output of the scanner, handed to the review sheet.
struct CapturedCard: Identifiable {
    let id = UUID()
    var front: UIImage
    var back: UIImage?
}

/// Persistence operations shared by the review, edit and detail screens.
enum CardActions {
    static func insertCard(
        front: UIImage,
        back: UIImage?,
        displayName: String,
        contextNote: String,
        frontText: String,
        backText: String,
        tags: [CardTag],
        in context: ModelContext
    ) throws -> BusinessCard {
        let store = CardImageStore.shared
        let frontFile = try store.save(front)
        let backFile = try back.map { try store.save($0) }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let card = BusinessCard(
            displayName: name.isEmpty ? "Untitled Card" : name,
            contextNote: contextNote.trimmingCharacters(in: .whitespacesAndNewlines),
            frontImageFile: frontFile,
            backImageFile: backFile,
            frontOCRText: frontText,
            backOCRText: backText,
            isPortrait: front.isPortraitShaped
        )
        context.insert(card)
        card.tags = tags
        card.rebuildSearchIndex()
        return card
    }

    /// Replaces (or adds, or with `nil` removes) one side's image and re-indexes it.
    static func setImage(_ image: UIImage?, for side: CardSide, of card: BusinessCard) async {
        let store = CardImageStore.shared
        let newFile = image.flatMap { try? store.save($0) }
        switch side {
        case .front:
            guard let newFile, let image else { return }
            store.delete(card.frontImageFile)
            card.frontImageFile = newFile
            card.isPortrait = image.isPortraitShaped
        case .back:
            store.delete(card.backImageFile)
            card.backImageFile = newFile
        }
        let text = if let image { OCRService.fullText(of: await OCRService.recognize(image)) } else { "" }
        if side == .front { card.frontOCRText = text } else { card.backOCRText = text }
        card.rebuildSearchIndex()
    }

    static func rotate(_ side: CardSide, of card: BusinessCard) async {
        let fileName = side == .front ? card.frontImageFile : card.backImageFile
        guard let fileName, let image = await CardImageStore.shared.loadFullImage(named: fileName) else { return }
        await setImage(image.rotatedClockwise(), for: side, of: card)
    }

    static func delete(_ card: BusinessCard, in context: ModelContext) {
        CardImageStore.shared.delete(card.frontImageFile)
        CardImageStore.shared.delete(card.backImageFile)
        context.delete(card)
    }
}
