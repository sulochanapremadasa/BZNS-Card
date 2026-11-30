//
//  FilterPillsBar.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

enum CardFilter: Hashable {
    case all
    case favorites
    case tag(String)

    func includes(_ card: BusinessCard) -> Bool {
        switch self {
        case .all: true
        case .favorites: card.isFavorite
        case .tag(let name): card.tags.contains { $0.name == name }
        }
    }
}

/// Horizontal chips: All, Favorites, then user tags, plus a "+" to add a tag.
struct FilterPillsBar: View {
    @Binding var selection: CardFilter
    let tags: [CardTag]

    @Environment(\.modelContext) private var modelContext
    @State private var isAddingTag = false

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                pill("All", systemImage: nil, filter: .all)
                pill("Favorites", systemImage: "star.fill", filter: .favorites)
                ForEach(tags) { tag in
                    pill(tag.name, systemImage: "circle.fill", tint: tag.color, filter: .tag(tag.name))
                        .contextMenu {
                            Button("Delete Tag", systemImage: "trash", role: .destructive) {
                                if selection == .tag(tag.name) { selection = .all }
                                let cards = tag.cards
                                modelContext.delete(tag)
                                cards.forEach { $0.rebuildSearchIndex() }
                            }
                        }
                }
                Button("New Tag", systemImage: "plus") { isAddingTag = true }
                    .labelStyle(.iconOnly)
                    .adaptiveGlassButtonStyle()
                    .buttonBorderShape(.circle)
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $isAddingTag) {
            NewTagSheet { selection = .tag($0.name) }
        }
    }

    @ViewBuilder
    private func pill(_ title: String, systemImage: String?, tint: Color = .yellow, filter: CardFilter) -> some View {
        let isSelected = selection == filter
        Button {
            withAnimation(.snappy) { selection = filter }
        } label: {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: systemImage == "circle.fill" ? 7 : 11))
                        .foregroundStyle(isSelected ? .white : tint)
                }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
        }
        .buttonStyle(PillButtonStyle(isSelected: isSelected))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PillButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .adaptiveGlass(in: .capsule, tint: isSelected ? .accentColor : nil, interactive: true)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}
