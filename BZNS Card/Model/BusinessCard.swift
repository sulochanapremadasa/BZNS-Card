//
//  BusinessCard.swift
//  BZNS Card
//

import Foundation
import SwiftData

/// A scanned business card. Images live on disk (see `CardImageStore`);
/// the model only stores file names plus the on-device OCR text.
@Model
final class BusinessCard {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var displayName: String = ""
    var contextNote: String = ""
    /// Position / job title, auto-filled from OCR and editable.
    var jobTitle: String = ""
    /// Primary phone number, auto-filled from OCR and editable.
    var phoneNumber: String = ""
    /// WhatsApp number when the card lists one; empty falls back to `phoneNumber`.
    var whatsAppNumber: String = ""
    var isFavorite: Bool = false
    var frontImageFile: String = ""
    var backImageFile: String?
    var frontOCRText: String = ""
    var backOCRText: String = ""
    var isPortrait: Bool = false
    /// Normalized concatenation of every searchable field, rebuilt on change.
    var searchIndex: String = ""

    @Relationship(inverse: \CardTag.cards)
    var tags: [CardTag] = []

    init(
        displayName: String,
        contextNote: String = "",
        frontImageFile: String,
        backImageFile: String? = nil,
        frontOCRText: String = "",
        backOCRText: String = "",
        isPortrait: Bool = false
    ) {
        self.displayName = displayName
        self.contextNote = contextNote
        self.frontImageFile = frontImageFile
        self.backImageFile = backImageFile
        self.frontOCRText = frontOCRText
        self.backOCRText = backOCRText
        self.isPortrait = isPortrait
        autofillDetailsFromOCR()
        rebuildSearchIndex()
    }

    var hasBack: Bool { backImageFile != nil }

    var allOCRText: String {
        [frontOCRText, backOCRText].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// The first tag, shown as the card's category in the list.
    var category: CardTag? { tags.min { $0.sortOrder < $1.sortOrder } }

    /// Fills empty position/phone fields from the recognized text.
    func autofillDetailsFromOCR() {
        if jobTitle.isEmpty {
            jobTitle = ContactParser.guessJobTitle(in: frontOCRText, name: displayName) ?? ""
        }
        if phoneNumber.isEmpty {
            phoneNumber = ContactParser.extract(from: allOCRText).phones.first ?? ""
        }
        if whatsAppNumber.isEmpty {
            whatsAppNumber = ContactParser.guessWhatsAppNumber(in: allOCRText) ?? ""
        }
    }

    func rebuildSearchIndex() {
        let parts = [displayName, contextNote, jobTitle, phoneNumber, whatsAppNumber, frontOCRText, backOCRText] + tags.map(\.name)
        searchIndex = SearchNormalizer.normalize(parts.joined(separator: " "))
    }

    /// Every whitespace-separated term in the query must appear somewhere.
    func matches(_ query: String) -> Bool {
        let terms = SearchNormalizer.normalize(query).split(whereSeparator: \.isWhitespace)
        return terms.allSatisfy { searchIndex.contains($0) }
    }
}

nonisolated enum SearchNormalizer {
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
    }
}
