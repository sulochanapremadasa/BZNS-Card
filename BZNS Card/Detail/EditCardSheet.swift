//
//  EditCardSheet.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

/// Lightweight editing: name, context, tags, and per-side image fixes.
struct EditCardSheet: View {
    @Bindable var card: BusinessCard

    @Environment(\.dismiss) private var dismiss
    @Query private var allTags: [CardTag]

    @State private var selectedTags: Set<String> = []
    @State private var scanningSide: CardSide?
    @State private var scanResult: CapturedCard?
    @State private var pendingSide: CardSide = .front
    @State private var isWorking = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Card") {
                    TextField("Name or company", text: $card.displayName)
                        .textInputAutocapitalization(.words)
                    TextField("Position", text: $card.jobTitle)
                        .textInputAutocapitalization(.words)
                    TextField("Phone", text: $card.phoneNumber)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField("WhatsApp (defaults to phone)", text: $card.whatsAppNumber)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField("Where did we meet?", text: $card.contextNote, axis: .vertical)
                        .lineLimit(1...4)
                    Toggle("Favorite", systemImage: "star", isOn: $card.isFavorite)
                }

                Section("Tags") {
                    TagPicker(selection: $selectedTags)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }

                Section {
                    Button("Rotate Front 90°", systemImage: "rotate.right") { run { await CardActions.rotate(.front, of: card) } }
                    Button("Retake Front", systemImage: "camera") { startScan(.front) }
                    if card.hasBack {
                        Button("Rotate Back 90°", systemImage: "rotate.right") { run { await CardActions.rotate(.back, of: card) } }
                        Button("Retake Back", systemImage: "camera") { startScan(.back) }
                        Button("Remove Back", systemImage: "rectangle.badge.minus", role: .destructive) {
                            run { await CardActions.setImage(nil, for: .back, of: card) }
                        }
                    } else {
                        Button("Scan Back Side", systemImage: "camera") { startScan(.back) }
                    }
                } header: {
                    HStack {
                        Text("Sides")
                        if isWorking { ProgressView().controlSize(.mini) }
                    }
                }
                .disabled(isWorking)

                if !card.allOCRText.isEmpty {
                    Section {
                        Text(card.allOCRText)
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    } header: {
                        Text("Recognized Text")
                    } footer: {
                        Text("Read on this device and used only for search.")
                    }
                }
            }
            .navigationTitle("Edit Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { finish() }
                        .adaptiveGlassButtonStyle(prominent: true)
                }
            }
            .onAppear { selectedTags = Set(card.tags.map(\.name)) }
            .fullScreenCover(item: $scanningSide, onDismiss: applyScan) { side in
                ScannerView(mode: .single(side)) { scanResult = $0 }
            }
        }
    }

    private func startScan(_ side: CardSide) {
        pendingSide = side
        scanningSide = side
    }

    private func applyScan() {
        guard let image = scanResult?.front else { return }
        scanResult = nil
        let side = pendingSide
        run { await CardActions.setImage(image, for: side, of: card) }
    }

    private func run(_ work: @escaping () async -> Void) {
        isWorking = true
        Task {
            await work()
            isWorking = false
        }
    }

    private func finish() {
        card.tags = allTags.filter { selectedTags.contains($0.name) }
        if card.displayName.trimmingCharacters(in: .whitespaces).isEmpty {
            card.displayName = "Untitled Card"
        }
        card.rebuildSearchIndex()
        dismiss()
    }
}
