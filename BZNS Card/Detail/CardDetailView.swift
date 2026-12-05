//
//  CardDetailView.swift
//  BZNS Card
//

import SwiftUI
import SwiftData
import Contacts

/// The hero detail: large flippable card, context, and the bottom action dock.
struct CardDetailView: View {
    @Bindable var card: BusinessCard

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var flipTrigger = 0
    @State private var isShowingBack = false
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    @State private var contactDraft: ContactDraft?
    @State private var shareItems: [URL] = []

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 20) {
                FlippableCardView(card: card, flipTrigger: flipTrigger, isShowingBack: $isShowingBack)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                    .frame(height: proxy.size.height * 0.5)

                sideIndicator

                ScrollView {
                    infoSection
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .padding(.top, 8)
        }
        .background { AuroraBackground() }
        .safeAreaInset(edge: .bottom) {
            ActionDock(
                hasBack: card.hasBack,
                shareItems: shareItems,
                shareSubject: card.displayName,
                onFlip: { flipTrigger += 1 },
                onSaveToContacts: prepareContact,
                onEdit: { isEditing = true },
                onDelete: { isConfirmingDelete = true }
            )
            .padding(.horizontal)
            .padding(.bottom, 4)
        }
        .navigationTitle(card.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(card.isFavorite ? "Unfavorite" : "Favorite", systemImage: card.isFavorite ? "star.fill" : "star") {
                    card.isFavorite.toggle()
                }
                .tint(card.isFavorite ? .yellow : nil)
                .sensoryFeedback(.selection, trigger: card.isFavorite)
            }
        }
        .sheet(isPresented: $isEditing) {
            EditCardSheet(card: card)
        }
        .sheet(item: $contactDraft) { draft in
            NewContactView(contact: draft.contact) { contactDraft = nil }
                .ignoresSafeArea()
        }
        .confirmationDialog("Delete this card?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Card", role: .destructive) {
                dismiss()
                // Delete after the pop transition so the detail view never reads a deleted model.
                let card = card
                let context = modelContext
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation { CardActions.delete(card, in: context) }
                }
            }
        } message: {
            Text("Both sides and all notes are removed from all your devices.")
        }
        .task(id: [card.frontImageFile, card.backImageFile ?? "", card.displayName]) {
            shareItems = await makeShareItems()
        }
    }

    private var sideIndicator: some View {
        HStack(spacing: 6) {
            if card.hasBack {
                Capsule().fill(isShowingBack ? Color.secondary.opacity(0.35) : Color.primary)
                    .frame(width: isShowingBack ? 6 : 16, height: 6)
                Capsule().fill(isShowingBack ? Color.primary : Color.secondary.opacity(0.35))
                    .frame(width: isShowingBack ? 16 : 6, height: 6)
            } else {
                Text("Single-sided card")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .animation(.snappy, value: isShowingBack)
        .accessibilityHidden(true)
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(card.displayName)
                .font(.title2.bold())
            if !card.jobTitle.isEmpty {
                Text(card.jobTitle)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            if let phoneURL = card.phoneURL {
                // Tap to call, long press to copy the number.
                Label(card.phoneNumber, systemImage: "phone.fill")
                    .font(.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.call)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.call.opacity(0.12), in: .capsule)
                    .copyableNumber(card.phoneNumber, opening: phoneURL, actionHint: "call")
            }
            if let whatsAppURL = card.whatsAppURL {
                // Tap to open WhatsApp, long press to copy the number.
                Label {
                    Text(card.effectiveWhatsAppNumber)
                } icon: {
                    Image("whatsapp-symbol-logo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 18, height: 18)
                }
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.06), in: .capsule)
                .copyableNumber(card.effectiveWhatsAppNumber, opening: whatsAppURL, actionHint: "open WhatsApp")
                .accessibilityLabel("WhatsApp \(card.effectiveWhatsAppNumber)")
            }
            if !card.contextNote.isEmpty {
                Label(card.contextNote, systemImage: "quote.bubble")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            if !card.tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(card.tags) { tag in
                        Text(tag.name)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(tag.color.opacity(0.18), in: .capsule)
                            .foregroundStyle(tag.color)
                    }
                }
            }
            Text("Added \(card.createdAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func prepareContact() {
        card.restoreLocalImages()
        let thumbnail = CardImageStore.shared.thumbnail(named: card.frontImageFile, maxPixelSize: 600)
        let contact = ContactParser.makeContact(
            name: card.displayName,
            jobTitle: card.jobTitle,
            phone: card.phoneNumber,
            ocrText: card.allOCRText,
            note: card.contextNote,
            imageData: thumbnail?.jpegData(compressionQuality: 0.8)
        )
        contactDraft = ContactDraft(contact: contact)
    }

    /// Copies the images to nicely named temp files and generates a `.vcf`.
    private func makeShareItems() async -> [URL] {
        card.restoreLocalImages()
        let store = CardImageStore.shared
        let baseName = card.displayName.safeFileName
        let temp = FileManager.default.temporaryDirectory
        var items: [URL] = []

        let sides: [(String?, String)] = [(card.frontImageFile, "Front"), (card.backImageFile, "Back")]
        for (fileName, label) in sides {
            guard let fileName else { continue }
            let destination = temp.appending(path: "\(baseName) – \(label).jpg")
            try? FileManager.default.removeItem(at: destination)
            if (try? FileManager.default.copyItem(at: store.url(for: fileName), to: destination)) != nil {
                items.append(destination)
            }
        }

        let contact = ContactParser.makeContact(
            name: card.displayName, jobTitle: card.jobTitle, phone: card.phoneNumber,
            ocrText: card.allOCRText, note: card.contextNote,
            imageData: store.thumbnail(named: card.frontImageFile, maxPixelSize: 400)?.jpegData(compressionQuality: 0.7)
        )
        if let vcf = try? VCardExporter.vcfFile(for: contact, fileName: baseName) {
            items.append(vcf)
        }
        return items
    }
}

/// Makes a number pill tappable to open `url` and long-pressable to copy `number`,
/// with press feedback, a success haptic, and a brief "Copied" label.
private struct CopyableNumberModifier: ViewModifier {
    let number: String
    let url: URL
    let actionHint: String

    @Environment(\.openURL) private var openURL
    @State private var isPressing = false
    @State private var copyCount = 0
    @State private var showsCopied = false

    func body(content: Content) -> some View {
        content
            .contentShape(.capsule)
            .scaleEffect(isPressing ? 0.95 : 1)
            .brightness(isPressing ? -0.03 : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: isPressing)
            .onTapGesture { openURL(url) }
            .onLongPressGesture(minimumDuration: 0.5) {
                copy()
            } onPressingChanged: { isPressing = $0 }
            .sensoryFeedback(.success, trigger: copyCount)
            .overlay(alignment: .trailing) {
                if showsCopied {
                    Label("Copied", systemImage: "checkmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .alignmentGuide(.trailing) { $0[.leading] - 10 }
                        .transition(.opacity)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Double tap to \(actionHint). Use actions to copy.")
            .accessibilityAction { openURL(url) }
            .accessibilityAction(named: "Copy Number") { copy() }
    }

    private func copy() {
        UIPasteboard.general.string = number
        copyCount += 1
        withAnimation { showsCopied = true }
        let count = copyCount
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            // Only hide if no newer copy happened in the meantime.
            if count == copyCount {
                withAnimation { showsCopied = false }
            }
        }
    }
}

private extension View {
    func copyableNumber(_ number: String, opening url: URL, actionHint: String) -> some View {
        modifier(CopyableNumberModifier(number: number, url: url, actionHint: actionHint))
    }
}

struct ContactDraft: Identifiable {
    let id = UUID()
    let contact: CNMutableContact
}
