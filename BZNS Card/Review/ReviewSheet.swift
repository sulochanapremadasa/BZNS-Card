//
//  ReviewSheet.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

/// Shown right after scanning: check quality, rotate/retake, and add minimal context.
struct ReviewSheet: View {
    @State var capture: CapturedCard

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var allTags: [CardTag]

    @State private var side: CardSide = .front
    @State private var displayName = ""
    @State private var nameWasEdited = false
    @State private var contextNote = ""
    @State private var selectedTags: Set<String> = []

    @State private var frontText = ""
    @State private var backText = ""
    @State private var isRecognizing = false
    /// Bumped whenever an image changes so OCR re-runs.
    @State private var imageRevision = 0

    @State private var retakeSide: CardSide?
    /// Remembered because `retakeSide` is cleared when the cover dismisses.
    @State private var retakeResultSide: CardSide = .front
    @State private var retakeResult: CapturedCard?
    @State private var errorMessage: String?

    private var currentImage: UIImage? { side == .front ? capture.front : capture.back }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    preview
                    fields
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Review Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", action: save)
                        .adaptiveGlassButtonStyle(prominent: true)
                        .disabled(isRecognizing)
                }
            }
            .interactiveDismissDisabled()
            .task(id: imageRevision) { await recognize() }
            .fullScreenCover(item: $retakeSide, onDismiss: applyRetake) { side in
                ScannerView(mode: .single(side)) { retakeResult = $0 }
            }
            .alert("Couldn't Save Card", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - Preview

    private var preview: some View {
        VStack(spacing: 14) {
            Picker("Side", selection: $side) {
                ForEach(CardSide.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            Group {
                if let currentImage {
                    LetterboxedImage(image: currentImage)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "rectangle.dashed")
                            .font(.largeTitle)
                        Text("No back side")
                            .font(.subheadline)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground))
                }
            }
            .aspectRatio(businessCardAspectRatio, contentMode: .fit)
            .cardChrome()
            .animation(.snappy, value: side)

            HStack(spacing: 12) {
                if currentImage != nil {
                    Button("Rotate", systemImage: "rotate.right") { rotateCurrentSide() }
                    Button("Retake", systemImage: "camera") { startRetake(side) }
                    if side == .back {
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            capture.back = nil
                            backText = ""
                        }
                    }
                } else {
                    Button("Scan Back", systemImage: "camera") { startRetake(.back) }
                }
            }
            .adaptiveGlassButtonStyle()
            .font(.subheadline)
        }
    }

    // MARK: - Fields

    private var fields: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Name or Label").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if isRecognizing {
                        ProgressView().controlSize(.mini)
                        Text("Reading card…").font(.caption).foregroundStyle(.secondary)
                    } else if !nameWasEdited && !displayName.isEmpty {
                        Label("Auto-filled", systemImage: "sparkles")
                            .font(.caption)
                            .foregroundStyle(.tint)
                    }
                }
                TextField("Name or company", text: Binding(
                    get: { displayName },
                    set: { displayName = $0; nameWasEdited = true }
                ))
                .font(.title3.weight(.semibold))
                .textInputAutocapitalization(.words)
                .padding(12)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Context").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                TextField("Where did we meet?", text: $contextNote, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Tags").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                TagPicker(selection: $selectedTags)
            }
        }
    }

    // MARK: - Actions

    private func recognize() async {
        isRecognizing = true
        defer { isRecognizing = false }
        let front = capture.front
        let back = capture.back
        async let frontLines = OCRService.recognize(front)
        async let backLines: [RecognizedLine] = if let back { OCRService.recognize(back) } else { [] }
        let (lines, reverseLines) = await (frontLines, backLines)
        frontText = OCRService.fullText(of: lines)
        backText = OCRService.fullText(of: reverseLines)
        if !nameWasEdited, let name = OCRService.suggestedName(from: lines) ?? OCRService.suggestedName(from: reverseLines) {
            displayName = name
        }
    }

    private func rotateCurrentSide() {
        switch side {
        case .front: capture.front = capture.front.rotatedClockwise()
        case .back: capture.back = capture.back?.rotatedClockwise()
        }
        imageRevision += 1
    }

    private func startRetake(_ side: CardSide) {
        retakeResultSide = side
        retakeSide = side
    }

    private func applyRetake() {
        // In single-side mode the scanner always returns its image as `front`.
        guard let retakeResult else { return }
        switch retakeResultSide {
        case .front: capture.front = retakeResult.front
        case .back: capture.back = retakeResult.front
        }
        self.retakeResult = nil
        imageRevision += 1
    }

    private func save() {
        do {
            let tags = allTags.filter { selectedTags.contains($0.name) }
            _ = try CardActions.insertCard(
                front: capture.front,
                back: capture.back,
                displayName: displayName,
                contextNote: contextNote,
                frontText: frontText,
                backText: backText,
                tags: tags,
                in: modelContext
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
