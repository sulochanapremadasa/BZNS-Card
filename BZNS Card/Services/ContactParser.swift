//
//  ContactParser.swift
//  BZNS Card
//

import Foundation
import Contacts

/// Turns raw OCR text into contact fields with `NSDataDetector`, on demand.
nonisolated enum ContactParser {
    struct Fields: Equatable {
        var phones: [String] = []
        var emails: [String] = []
        var urls: [String] = []
        var addresses: [[NSTextCheckingKey: String]] = []
    }

    private static let detector = try? NSDataDetector(
        types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue
            | NSTextCheckingResult.CheckingType.link.rawValue
            | NSTextCheckingResult.CheckingType.address.rawValue
    )

    private static let emailRegex = /[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}/

    static func containsContactData(_ text: String) -> Bool {
        if text.contains("@") { return true }
        let range = NSRange(text.startIndex..., in: text)
        return (detector?.numberOfMatches(in: text, range: range) ?? 0) > 0
    }

    private static let titleKeywords = [
        "ceo", "cfo", "cto", "coo", "vp", "dds", "md", "founder", "owner", "president", "director",
        "manager", "head", "lead", "chief", "officer", "partner", "principal", "engineer", "developer",
        "designer", "consultant", "specialist", "analyst", "coordinator", "associate", "assistant",
        "executive", "agent", "attorney", "lawyer", "advisor", "architect", "photographer", "photography",
        "plumber", "electrician", "realtor", "broker", "accountant", "dentist", "doctor", "nurse",
        "therapist", "chef", "artist", "writer", "editor", "producer", "sales", "marketing", "representative"
    ]

    /// Picks a line that looks like a position: one containing a common title keyword,
    /// otherwise the line right below the name.
    static func guessJobTitle(in text: String, name: String) -> String? {
        let lines = text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !containsContactData($0) && $0.count <= 40 }
        let candidates = lines.filter { $0.caseInsensitiveCompare(name) != .orderedSame }

        if let keywordLine = candidates.first(where: { line in
            let words = line.lowercased().split { !$0.isLetter }
            return words.contains { titleKeywords.contains(String($0)) }
        }) {
            return keywordLine
        }
        if let nameIndex = lines.firstIndex(where: { $0.caseInsensitiveCompare(name) == .orderedSame }),
           lines.indices.contains(nameIndex + 1) {
            return lines[nameIndex + 1]
        }
        return nil
    }

    /// Returns the phone number on a line labelled WhatsApp (e.g. "WhatsApp: +94 77…", "WA +1…").
    static func guessWhatsAppNumber(in text: String) -> String? {
        for line in text.split(separator: "\n") {
            let lowered = line.lowercased()
            let compact = lowered.replacingOccurrences(of: " ", with: "")
            let trimmed = lowered.trimmingCharacters(in: .whitespaces)
            guard compact.contains("whatsapp") || trimmed.hasPrefix("wa:") || trimmed.hasPrefix("wa ") else { continue }
            let lineText = String(line)
            let range = NSRange(lineText.startIndex..., in: lineText)
            let match = detector?.matches(in: lineText, range: range).first { $0.resultType == .phoneNumber }
            if let phone = match?.phoneNumber { return phone }
        }
        return nil
    }

    static func extract(from text: String) -> Fields {
        var fields = Fields()
        fields.emails = text.matches(of: emailRegex).map { String($0.output).lowercased() }

        let range = NSRange(text.startIndex..., in: text)
        detector?.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match else { return }
            switch match.resultType {
            case .phoneNumber:
                if let phone = match.phoneNumber { fields.phones.append(phone) }
            case .link:
                guard let url = match.url else { return }
                if url.scheme == "mailto" {
                    fields.emails.append(url.absoluteString.replacingOccurrences(of: "mailto:", with: "").lowercased())
                } else if let matched = Range(match.range, in: text) {
                    fields.urls.append(String(text[matched]))
                }
            case .address:
                if let components = match.addressComponents { fields.addresses.append(components) }
            default:
                break
            }
        }
        fields.phones = fields.phones.uniqued()
        fields.emails = fields.emails.uniqued()
        fields.urls = fields.urls.uniqued()
        return fields
    }

    /// Builds a contact for the system "New Contact" sheet.
    static func makeContact(
        name: String,
        jobTitle: String = "",
        phone: String = "",
        ocrText: String,
        note: String,
        imageData: Data?
    ) -> CNMutableContact {
        let contact = CNMutableContact()
        var fields = extract(from: ocrText)
        // The user-confirmed phone number goes first.
        if !phone.isEmpty {
            fields.phones = ([phone] + fields.phones).uniqued()
        }
        contact.jobTitle = jobTitle

        if let components = PersonNameComponentsFormatter().personNameComponents(from: name),
           components.givenName != nil || components.familyName != nil {
            contact.givenName = components.givenName ?? ""
            contact.familyName = components.familyName ?? ""
        } else {
            contact.givenName = name
        }

        // Guess the organization: the first meaningful line that isn't the name or contact data.
        contact.organizationName = ocrText
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { line in
                line.count > 2 && line.caseInsensitiveCompare(name) != .orderedSame && !containsContactData(line)
            } ?? ""

        contact.phoneNumbers = fields.phones.map {
            CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: $0))
        }
        contact.emailAddresses = fields.emails.map { CNLabeledValue(label: CNLabelWork, value: $0 as NSString) }
        contact.urlAddresses = fields.urls.map { CNLabeledValue(label: CNLabelURLAddressHomePage, value: $0 as NSString) }
        contact.postalAddresses = fields.addresses.map { components in
            let address = CNMutablePostalAddress()
            address.street = components[.street] ?? ""
            address.city = components[.city] ?? ""
            address.state = components[.state] ?? ""
            address.postalCode = components[.zip] ?? ""
            address.country = components[.country] ?? ""
            return CNLabeledValue(label: CNLabelWork, value: address.copy() as! CNPostalAddress)
        }
        contact.note = note
        contact.imageData = imageData
        return contact
    }
}

/// Writes `.vcf` files for sharing.
nonisolated enum VCardExporter {
    static func vcfFile(for contact: CNContact, fileName: String) throws -> URL {
        // vCards don't round-trip notes reliably; image data is kept as the photo.
        let data = try CNContactVCardSerialization.data(with: [contact])
        let url = FileManager.default.temporaryDirectory.appending(path: "\(fileName.safeFileName).vcf")
        try data.write(to: url, options: .atomic)
        return url
    }
}

nonisolated extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

nonisolated extension String {
    var safeFileName: String {
        let cleaned = components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Card" : cleaned
    }
}
