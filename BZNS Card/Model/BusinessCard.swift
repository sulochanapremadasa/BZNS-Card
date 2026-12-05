//
//  BusinessCard.swift
//  BZNS Card
//

import Foundation
import SwiftData

/// A scanned business card. The JPEG bytes are stored in SwiftData (external
/// storage) so they sync through iCloud; `CardImageStore` keeps a local file
/// cache keyed by the file names for fast, downsampled loading.
@Model
final class BusinessCard {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    /// Bumped by "Upload All to iCloud" so CloudKit re-exports the record.
    var modifiedAt: Date = Date.now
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
    /// Synced image bytes; restored into the local file cache when missing.
    @Attribute(.externalStorage) var frontImageData: Data?
    @Attribute(.externalStorage) var backImageData: Data?
    var frontOCRText: String = ""
    var backOCRText: String = ""
    var isPortrait: Bool = false
    /// Normalized concatenation of every searchable field, rebuilt on change.
    var searchIndex: String = ""

    /// Optional because CloudKit requires every relationship to be optional.
    @Relationship(originalName: "tags", inverse: \CardTag.cardList)
    var tagList: [CardTag]? = []

    var tags: [CardTag] {
        get { tagList ?? [] }
        set { tagList = newValue }
    }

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

    /// Writes synced image bytes to the local file cache when a file is missing,
    /// e.g. for a card that arrived from another device via iCloud.
    func restoreLocalImages() {
        let store = CardImageStore.shared
        store.restoreIfMissing(frontImageFile, data: frontImageData)
        store.restoreIfMissing(backImageFile, data: backImageData)
    }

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
