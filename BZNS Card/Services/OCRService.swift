//
//  OCRService.swift
//  BZNS Card
//

import Foundation
import Vision
import UIKit

nonisolated struct RecognizedLine: Sendable, Hashable {
    let text: String
    /// Normalized Vision coordinates (origin bottom-left).
    let box: CGRect
}

/// 100% on-device text recognition using Vision.
nonisolated enum OCRService {
    @concurrent static func recognize(_ image: UIImage) async -> [RecognizedLine] {
        guard let cgImage = image.normalizedUp().cgImage else { return [] }
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        do {
            let observations = try await request.perform(on: cgImage)
            return observations.compactMap { observation in
                guard let candidate = observation.topCandidates(1).first else { return nil }
                return RecognizedLine(text: candidate.string, box: observation.boundingBox.cgRect)
            }
        } catch {
            return []
        }
    }

    /// Lines joined top-to-bottom, left-to-right.
    static func fullText(of lines: [RecognizedLine]) -> String {
        lines.sorted { lhs, rhs in
            abs(lhs.box.midY - rhs.box.midY) > 0.02 ? lhs.box.midY > rhs.box.midY : lhs.box.minX < rhs.box.minX
        }
        .map(\.text)
        .joined(separator: "\n")
    }

    /// The largest block of text that isn't a phone number, email, URL or address
    /// — usually the person's or company's name.
    static func suggestedName(from lines: [RecognizedLine]) -> String? {
        let candidates = lines.filter { line in
            let text = line.text.trimmingCharacters(in: .whitespaces)
            let letters = text.filter(\.isLetter).count
            return letters >= 2 && !ContactParser.containsContactData(text)
        }
        let best = candidates.max { lhs, rhs in
            if abs(lhs.box.height - rhs.box.height) > 0.005 { return lhs.box.height < rhs.box.height }
            return lhs.box.midY < rhs.box.midY // prefer the topmost on ties
        }
        return best?.text.trimmingCharacters(in: .whitespaces)
    }
}
