//
//  WalletListView.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

/// Alphabetical directory of cards as floating tiles with one-tap Call and Message.
struct WalletListView: View {
    let cards: [BusinessCard]
    let namespace: Namespace.ID

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    /// Cards grouped by the first letter of their name, A–Z, with "#" last.
    private var sections: [(letter: String, cards: [BusinessCard])] {
        let grouped = Dictionary(grouping: cards) { card -> String in
            guard let first = card.displayName.first, first.isLetter else { return "#" }
            return String(first).uppercased()
        }
        return grouped
            .map { (letter: $0.key, cards: $0.value.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }) }
            .sorted { lhs, rhs in
                if lhs.letter == "#" { return false }
                if rhs.letter == "#" { return true }
                return lhs.letter < rhs.letter
            }
    }

    var body: some View {
        List {
            ForEach(sections, id: \.letter) { section in
                Section {
                    ForEach(section.cards) { card in
                        CardListTile(card: card, namespace: namespace)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .contextMenu { CardContextMenu(card: card) }
                            .swipeActions(edge: .leading) {
                                if let url = card.phoneURL {
                                    Button("Call", systemImage: "phone.fill") { openURL(url) }
                                        .tint(Theme.call)
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    withAnimation { CardActions.delete(card, in: modelContext) }
                                }
                                Button(
                                    card.isFavorite ? "Unfavorite" : "Favorite",
                                    systemImage: card.isFavorite ? "star.slash.fill" : "star.fill"
                                ) {
                                    withAnimation(.snappy) { card.isFavorite.toggle() }
                                }
                                .tint(Theme.warm)
                            }
                    }
                } header: {
                    SectionHeader(letter: section.letter, count: section.cards.count)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 0, trailing: 16))
                }
            }
        }
        .listStyle(.plain)
        // Tighten the gap between the last tile of a section and the next letter header.
        .listSectionSpacing(4)
        .environment(\.defaultMinListHeaderHeight, 0)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 100, for: .scrollContent)
        .animation(.snappy, value: cards.map(\.id))
    }
}

private struct SectionHeader: View {
    let letter: String
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(letter)
                .font(.title3.weight(.heavy))
                .foregroundStyle(Theme.brandGradient)
            Text("\(count)")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.quaternary, in: .capsule)
            Spacer()
        }
        .padding(.leading, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(letter), \(count) cards")
    }
}

/// A floating tile: card thumbnail, name, position, category, and a call/message bar.
private struct CardListTile: View {
    let card: BusinessCard
    let namespace: Namespace.ID

    @Environment(\.openURL) private var openURL
    @State private var callTaps = 0

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(14)

            Divider().padding(.horizontal, 14)

            contactBar
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.35), Color.primary.opacity(0.06)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        }
        .shadow(color: Theme.accent.opacity(0.10), radius: 14, y: 6)
        // Invisible link makes the whole tile navigate while the inner buttons stay tappable.
        .background {
            NavigationLink(value: card) { EmptyView() }
                .opacity(0)
        }
        .matchedTransitionSource(id: card.id, in: namespace)
        .sensoryFeedback(.impact(weight: .medium), trigger: callTaps)
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            StoredCardImage(fileName: card.frontImageFile, maxPixelSize: 300)
                .frame(width: 88, height: 88 / businessCardAspectRatio)
                .clipShape(.rect(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                }
                .overlay(alignment: .bottomTrailing) {
                    Text(card.initials)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Theme.avatarGradient(for: card.displayName), in: .circle)
                        .overlay { Circle().strokeBorder(Theme.surface, lineWidth: 2) }
                        .offset(x: 8, y: 8)
                }
                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(card.displayName)
                        .font(.headline)
                        .lineLimit(1)
                    if card.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.warm)
                            .transition(.scale.combined(with: .opacity))
                    }
                    if card.hasBack {
                        Image(systemName: "rectangle.on.rectangle.angled")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Text(card.jobTitle.isEmpty ? "No position" : card.jobTitle)
                    .font(.subheadline)
                    .foregroundStyle(card.jobTitle.isEmpty ? .tertiary : .secondary)
                    .lineLimit(1)

                CategoryChip(tag: card.category)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Contact bar

    @ViewBuilder
    private var contactBar: some View {
        if card.phoneURL != nil || card.whatsAppURL != nil {
            HStack(spacing: 10) {
                if let callURL = card.phoneURL {
                    Button {
                        callTaps += 1
                        openURL(callURL)
                    } label: {
                        Image(systemName: "phone.fill")
                            .font(.subheadline)
                            .foregroundStyle(Theme.call)
                            .frame(width: 34, height: 34)
                            .background(Theme.call.opacity(0.12), in: .circle)
                    }
                    .buttonStyle(PressableStyle(scale: 0.9))
                    .accessibilityLabel("Call \(card.displayName), \(card.phoneNumber)")
                }

                if let messageURL = card.messageURL {
                    Button {
                        openURL(messageURL)
                    } label: {
                        Image(systemName: "message.fill")
                            .font(.subheadline)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 34, height: 34)
                            .background(Theme.accent.opacity(0.12), in: .circle)
                    }
                    .buttonStyle(PressableStyle(scale: 0.9))
                    .accessibilityLabel("Message \(card.displayName)")
                }

                if let whatsAppURL = card.whatsAppURL {
                    Button {
                        openURL(whatsAppURL)
                    } label: {
                        Image("whatsapp-symbol-logo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .frame(width: 34, height: 34)
                            .background(Color.primary.opacity(0.06), in: .circle)
                    }
                    .buttonStyle(PressableStyle(scale: 0.9))
                    .accessibilityLabel("WhatsApp \(card.displayName)")
                }

                Spacer(minLength: 0)
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "phone.badge.waveform")
                Text("No phone number")
                Spacer()
            }
            .font(.footnote)
            .foregroundStyle(.tertiary)
            .padding(.vertical, 6)
        }
    }
}

#Preview("List View") {
    @Previewable @Namespace var namespace
    let container = try! ModelContainer(
        for: BusinessCard.self, CardTag.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    // Image-less placeholder cards, just enough to lay out the tiles.
    let cards = [
        BusinessCard(displayName: "Ava Chen", frontImageFile: "", frontOCRText: "Ava Chen\nCreative Director\n+1 (415) 555-0142"),
        BusinessCard(displayName: "Marco Rossi", frontImageFile: "", frontOCRText: "Marco Rossi\nMaster Plumber\nWhatsApp: +1 (312) 555-0199")
    ]
    cards.forEach { container.mainContext.insert($0) }
    return NavigationStack {
        WalletListView(cards: cards, namespace: namespace)
            .background { AuroraBackground() }
            .navigationTitle("Cards")
    }
    .modelContainer(container)
}

private struct CategoryChip: View {
    let tag: CardTag?

    var body: some View {
        if let tag {
            HStack(spacing: 4) {
                Circle().fill(tag.color).frame(width: 6, height: 6)
                Text(tag.name)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(tag.color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(tag.color.opacity(0.14), in: .capsule)
        } else {
            Text("Uncategorized")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.vertical, 4)
        }
    }
}
