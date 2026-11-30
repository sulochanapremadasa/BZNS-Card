//
//  NewTagSheet.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

/// Name a new tag and pick its color from the palette or a custom color well.
struct NewTagSheet: View {
    var onCreate: (CardTag) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @FocusState private var isNameFocused: Bool

    @State private var name = ""
    /// Selected palette key, or `nil` when the custom color is in use.
    @State private var paletteName: String? = CardTag.paletteOrder.first
    @State private var customColor = Theme.call

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var selectedColor: Color {
        paletteName.flatMap { CardTag.palette[$0] } ?? customColor
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Work, Services, Events…", text: $name)
                        .textInputAutocapitalization(.words)
                        .focused($isNameFocused)
                        .submitLabel(.done)
                        .onSubmit(create)
                }

                Section("Color") {
                    swatches
                        .padding(.vertical, 4)
                }

                Section("Preview") {
                    Label(trimmedName.isEmpty ? "New Tag" : trimmedName, systemImage: "circle.fill")
                        .font(.subheadline.weight(.medium))
                        .imageScale(.small)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(selectedColor)
                        .background(selectedColor.opacity(0.15), in: .capsule)
                        .animation(.snappy, value: paletteName)
                }
            }
            .navigationTitle("New Tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", systemImage: "checkmark", action: create)
                        .adaptiveGlassButtonStyle(prominent: true)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear {
                paletteName = CardTag.nextAutoColorName(in: modelContext)
                isNameFocused = true
            }
            .onChange(of: customColor) { paletteName = nil }
        }
        .presentationDetents([.medium, .large])
    }

    private var swatches: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 14) {
            ForEach(CardTag.paletteOrder, id: \.self) { key in
                let color = CardTag.palette[key] ?? .blue
                let isSelected = paletteName == key
                Button {
                    withAnimation(.snappy) { paletteName = key }
                } label: {
                    Circle()
                        .fill(color.gradient)
                        .frame(width: 36, height: 36)
                        .overlay {
                            if isSelected {
                                Image(systemName: "checkmark")
                                    .font(.footnote.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .padding(3)
                        .overlay { Circle().strokeBorder(isSelected ? color : .clear, lineWidth: 2) }
                }
                .buttonStyle(PressableStyle(scale: 0.9))
                .accessibilityLabel(key.capitalized)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }

            // Custom color well; choosing a color here selects it.
            ColorPicker("Custom color", selection: $customColor, supportsOpacity: false)
                .labelsHidden()
                .frame(width: 36, height: 36)
                .padding(3)
                .overlay { Circle().strokeBorder(paletteName == nil ? customColor : .clear, lineWidth: 2) }
        }
    }

    private func create() {
        guard !trimmedName.isEmpty else { return }
        let colorName = paletteName ?? CardTag.hexString(from: customColor)
        if let tag = CardTag.findOrCreate(named: trimmedName, colorName: colorName, in: modelContext) {
            onCreate(tag)
        }
        dismiss()
    }
}

#Preview {
    Text("Wallet")
        .sheet(isPresented: .constant(true)) {
            NewTagSheet { _ in }
        }
        .modelContainer(for: [BusinessCard.self, CardTag.self], inMemory: true)
}
