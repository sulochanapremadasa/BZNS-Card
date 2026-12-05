//
//  SyncMaintenance.swift
//  BZNS Card
//

import Foundation
import SwiftData

/// Housekeeping that keeps the local store consistent with iCloud sync.
/// Safe to run repeatedly (on launch and whenever the app becomes active).
enum SyncMaintenance {
    private static let imagesMigratedKey = "didMigrateImagesToSwiftData"

    static func run(in context: ModelContext) {
        guard let cards = try? context.fetch(FetchDescriptor<BusinessCard>()) else { return }
        migrateLocalImages(of: cards)
        mergeDuplicateTags(in: context)
        let referenced = Set(cards.flatMap { [$0.frontImageFile, $0.backImageFile].compactMap { $0 } })
        CardImageStore.shared.pruneFiles(keeping: referenced)
        try? context.save()
    }

    /// Marks every card and tag as changed so CloudKit uploads all of them again,
    /// first copying any file-only images into SwiftData. Returns the card count.
    @discardableResult
    static func markAllForUpload(in context: ModelContext) throws -> Int {
        let cards = try context.fetch(FetchDescriptor<BusinessCard>())
        let tags = try context.fetch(FetchDescriptor<CardTag>())
        migrateLocalImages(of: cards, force: true)
        let now = Date.now
        cards.forEach { $0.modifiedAt = now }
        tags.forEach { $0.modifiedAt = now }
        try context.save()
        return cards.count
    }

    /// Copies images saved before sync existed (files only) into SwiftData so they
    /// upload to iCloud. Runs once automatically; `force` re-checks every card.
    private static func migrateLocalImages(of cards: [BusinessCard], force: Bool = false) {
        let defaults = UserDefaults.standard
        guard force || !defaults.bool(forKey: imagesMigratedKey) else { return }
        let store = CardImageStore.shared
        for card in cards {
            if card.frontImageData == nil, !card.frontImageFile.isEmpty {
                card.frontImageData = store.data(named: card.frontImageFile)
            }
            if card.backImageData == nil, let back = card.backImageFile {
                card.backImageData = store.data(named: back)
            }
        }
        defaults.set(true, forKey: imagesMigratedKey)
    }

    /// Tags with the same name created on different devices sync as separate
    /// records; fold them into one, keeping the earliest-ordered tag.
    private static func mergeDuplicateTags(in context: ModelContext) {
        let descriptor = FetchDescriptor<CardTag>(sortBy: [SortDescriptor(\.sortOrder)])
        guard let tags = try? context.fetch(descriptor) else { return }
        var keepers: [String: CardTag] = [:]
        for tag in tags {
            let key = SearchNormalizer.normalize(tag.name)
            guard let keeper = keepers[key] else {
                keepers[key] = tag
                continue
            }
            for card in tag.cards {
                if !card.tags.contains(where: { $0 === keeper }) {
                    card.tags.append(keeper)
                }
                card.tags.removeAll { $0 === tag }
                card.rebuildSearchIndex()
            }
            context.delete(tag)
        }
    }
}
