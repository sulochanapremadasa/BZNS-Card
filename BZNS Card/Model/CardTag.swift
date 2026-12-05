//
//  CardTag.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

/// A user-created label (Work, Services, Events…) used by the filter pills.
@Model
final class CardTag {
    /// Not `.unique`: CloudKit doesn't support unique constraints. Duplicates created
    /// on separate devices are merged by `SyncMaintenance`.
    var name: String = ""
    var colorName: String = "blue"
    var sortOrder: Int = 0
    /// Bumped by "Upload All to iCloud" so CloudKit re-exports the record.
    var modifiedAt: Date = Date.now
    /// Optional because CloudKit requires every relationship to be optional.
    @Relationship(originalName: "cards")
    var cardList: [BusinessCard]? = []

    var cards: [BusinessCard] {
        get { cardList ?? [] }
        set { cardList = newValue }
    }

    init(name: String, colorName: String, sortOrder: Int) {
        self.name = name
        self.colorName = colorName
        self.sortOrder = sortOrder
    }

    /// `colorName` is either a palette key ("blue") or a custom "#RRGGBB" hex string.
    var color: Color {
        if let named = Self.palette[colorName] { return named }
        if colorName.hasPrefix("#"), let hex = UInt32(colorName.dropFirst(), radix: 16) {
            return Color(hex: hex)
        }
        return .blue
    }

    /// Encodes a picked color as "#RRGGBB" for storage in `colorName`.
    static func hexString(from color: Color) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let component = { (value: CGFloat) in Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", component(red), component(green), component(blue))
    }

    /// The palette color a new tag would get automatically.
    static func nextAutoColorName(in context: ModelContext) -> String {
        let count = (try? context.fetchCount(FetchDescriptor<CardTag>())) ?? 0
        return paletteOrder[count % paletteOrder.count]
    }

    static let palette: [String: Color] = [
        "blue": .blue, "orange": .orange, "green": .green, "pink": .pink,
        "purple": .purple, "teal": .teal, "indigo": .indigo, "red": .red
    ]
    static let paletteOrder = ["blue", "orange", "green", "pink", "purple", "teal", "indigo", "red"]

    /// Returns the existing tag with `name`, or inserts a new one with `colorName`
    /// (auto-picked from the palette when `nil`).
    @discardableResult
    static func findOrCreate(named rawName: String, colorName: String? = nil, in context: ModelContext) -> CardTag? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let existing = (try? context.fetch(FetchDescriptor<CardTag>())) ?? []
        if let match = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return match
        }
        let tag = CardTag(
            name: name,
            colorName: colorName ?? paletteOrder[existing.count % paletteOrder.count],
            sortOrder: (existing.map(\.sortOrder).max() ?? -1) + 1
        )
        context.insert(tag)
        return tag
    }
}
