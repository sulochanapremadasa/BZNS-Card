//
//  ActionDock.swift
//  BZNS Card
//

import SwiftUI
import Contacts
import ContactsUI

/// Icon-labeled quick actions below the hero card.
struct ActionDock: View {
    let hasBack: Bool
    let shareItems: [URL]
    let shareSubject: String
    let onFlip: () -> Void
    let onSaveToContacts: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            DockButton(title: "Flip", systemImage: "arrow.trianglehead.2.clockwise.rotate.90", action: onFlip)
                .disabled(!hasBack)
            DockButton(title: "Contacts", systemImage: "person.crop.circle.badge.plus", action: onSaveToContacts)
            ShareLink(items: shareItems, subject: Text(shareSubject)) {
                DockLabel(title: "Share", systemImage: "square.and.arrow.up")
            }
            .disabled(shareItems.isEmpty)
            DockButton(title: "Edit", systemImage: "pencil", action: onEdit)
            DockButton(title: "Delete", systemImage: "trash", role: .destructive, action: onDelete)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .adaptiveGlass(in: .rect(cornerRadius: 28))
        .frame(maxWidth: 520)
    }
}

private struct DockButton: View {
    let title: String
    let systemImage: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            DockLabel(title: title, systemImage: systemImage, isDestructive: role == .destructive)
        }
    }
}

private struct DockLabel: View {
    let title: String
    let systemImage: String
    var isDestructive = false

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.title3)
                .frame(height: 26)
            Text(title)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(isDestructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
        .opacity(isEnabled ? 1 : 0.35)
        .frame(maxWidth: .infinity, minHeight: 48)
        .contentShape(.rect)
    }
}

/// The system "New Contact" sheet, pre-filled from OCR. Needs no Contacts permission.
struct NewContactView: UIViewControllerRepresentable {
    let contact: CNMutableContact
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = CNContactViewController(forNewContact: contact)
        controller.contactStore = CNContactStore()
        controller.delegate = context.coordinator
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, CNContactViewControllerDelegate {
        let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func contactViewController(_ viewController: CNContactViewController, didCompleteWith contact: CNContact?) {
            onFinish()
        }
    }
}
