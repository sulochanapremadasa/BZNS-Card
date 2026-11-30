//
//  TagPicker.swift
//  BZNS Card
//

import SwiftUI
import SwiftData

/// Inline tag chips; tap to toggle, "+" to create a new tag.
struct TagPicker: View {
    @Binding var selection: Set<String>

    @Query(sort: \CardTag.sortOrder) private var tags: [CardTag]
    @State private var isAddingTag = false

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(tags) { tag in
                    let isSelected = selection.contains(tag.name)
                    Button {
                        if isSelected { selection.remove(tag.name) } else { selection.insert(tag.name) }
                    } label: {
                        Label(tag.name, systemImage: isSelected ? "checkmark" : "circle.fill")
                            .font(.subheadline.weight(.medium))
                            .imageScale(.small)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(isSelected ? .white : tag.color)
                            .background(isSelected ? tag.color : tag.color.opacity(0.15), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
                Button("New Tag", systemImage: "plus") { isAddingTag = true }
                    .font(.subheadline.weight(.medium))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $isAddingTag) {
            NewTagSheet { selection.insert($0.name) }
        }
    }
}
