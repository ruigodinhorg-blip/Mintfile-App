//
//  TagSuggestions.swift
//  OfficeFlow
//

import Foundation
import SwiftUI

// MARK: - Schlagwort-Vorschläge aus Scans

/// Leitet aus dem per Texterkennung erkannten Text von Scans automatisch
/// Schlagwort-Vorschläge ab: Firma im Kopfbereich, Rechnungsnummern,
/// Beträge und häufig vorkommende Begriffe – vollständig auf dem Gerät.
enum TagSuggestionEngine {

    /// Berechnet Vorschläge aus den erkannten Texten. Bereits vorhandene
    /// Schlagwörter werden ausgeschlossen, damit nichts doppelt landet.
    static func suggestions(ocrTexts: [String],
                            existingTags: [String],
                            limit: Int = 8) -> [String] {
        var results: [String] = []

        func add(_ raw: String) {
            let tag = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard tag.count >= 2, tag.count <= 32 else { return }
            let lower = tag.lowercased()
            guard !results.contains(where: { $0.lowercased() == lower }),
                  !existingTags.contains(where: { $0.lowercased() == lower }),
                  results.count < limit else { return }
            results.append(tag)
        }

        let text = ocrTexts.joined(separator: "\n")
        guard !text.isEmpty else { return [] }

        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // 1. Firma im Kopfbereich (erste Zeilen des Dokuments)
        if let company = companyLine(in: lines) {
            add(company)
        }

        // 2. Rechnungsnummern
        var invoiceCount = 0
        for number in invoiceNumbers(in: text) {
            guard invoiceCount < 2 else { break }
            let before = results.count
            add(number)
            if results.count > before { invoiceCount += 1 }
        }

        // 3. Beträge
        var amountCount = 0
        for amount in amounts(in: text) {
            guard amountCount < 2 else { break }
            let before = results.count
            add(amount)
            if results.count > before { amountCount += 1 }
        }

        // 4. Häufig vorkommende Begriffe füllen den Rest
        for term in frequentTerms(in: text, needed: limit - results.count) {
            add(term)
        }

        return results
    }

    // MARK: Firma im Kopfbereich

    private static let companyPattern =
        "(?i)\\b(gmbh|ohg|gbr|ltd|inc|corp|e\\.?k\\.|unternehmergesellschaft)\\b|\\b(AG|KGaA|KG|UG|SE|NV|BV|SA)\\b"

    private static func companyLine(in lines: [String]) -> String? {
        guard let regex = try? NSRegularExpression(pattern: companyPattern) else { return nil }
        for line in lines.prefix(8) {
            let ns = line as NSString
            guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            var name = ns.substring(to: match.range.upperBound)
            name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            // Ziffern und Adressreste am Ende entfernen – Firmenname bleibt übrig.
            while let last = name.last, last.isNumber || last == "." || last == "," {
                name.removeLast()
            }
            return name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    // MARK: Rechnungsnummern

    private static let invoicePatterns = [
        // "Rechnungs-Nr. 2024-0815", "Invoice No. INV-4711"
        "(?i)(?:rechnungs?\\s*[-\\s]?\\s*nr\\.?|rechnungsnummer|invoice\\s*(?:no\\.?|number)?)\\s*[:.#]?\\s*([A-Za-z0-9][A-Za-z0-9\\-/]{2,20})",
        // "RE-2024-001", "RG 4711", "INV/2024/0815"
        "\\b((?:RE|RG|INV)[-/ ]?\\d{2,}(?:[-/]\\d+)*)\\b"
    ]

    private static func invoiceNumbers(in text: String) -> [String] {
        var found: [String] = []
        for pattern in invoicePatterns {
            for capture in captures(of: pattern, in: text) {
                guard let value = capture.first else { continue }
                let cleaned = value
                    .trimmingCharacters(in: CharacterSet(charactersIn: " .,:;-"))
                guard !cleaned.isEmpty else { continue }
                let lower = cleaned.lowercased()
                if found.contains(where: { $0.lowercased() == lower }) { continue }
                found.append(cleaned)
            }
        }
        return found
    }

    // MARK: Beträge

    private static let amountPattern =
        "(\\d{1,3}(?:\\.\\d{3})*(?:,\\d{1,2})?|\\d+(?:[.,]\\d{1,2})?)\\s*(€|EUR|Euro|USD|CHF|\\$|£)"

    private static func amounts(in text: String) -> [String] {
        var found: [String] = []
        for capture in captures(of: amountPattern, in: text) {
            guard capture.count >= 2,
                  let tag = amountTag(number: capture[0], currency: capture[1]) else { continue }
            let lower = tag.lowercased()
            if found.contains(where: { $0.lowercased() == lower }) { continue }
            found.append(tag)
        }
        return found
    }

    /// Normalisiert einen Betrag zu einem stabilen Schlagwort
    /// ("1.234,56 €" → "1234.56 €", "1.850 €" → "1850 €").
    private static func amountTag(number raw: String, currency rawSymbol: String) -> String? {
        var number = raw.trimmingCharacters(in: .whitespaces)
        guard number.contains(where: { $0.isNumber }) else { return nil }

        let symbol: String
        switch rawSymbol.lowercased() {
        case "€", "eur", "euro": symbol = "€"
        case "$", "usd": symbol = "$"
        case "£": symbol = "£"
        default: symbol = rawSymbol.uppercased()
        }

        // Punkt und Komma eindeutig machen: das letzte Trennzeichen zählt.
        if number.contains(","), number.contains(".") {
            if number.lastIndex(of: ",")! > number.lastIndex(of: ".")! {
                number = number.replacingOccurrences(of: ".", with: "")
                    .replacingOccurrences(of: ",", with: ".")
            } else {
                number = number.replacingOccurrences(of: ",", with: "")
            }
        } else if number.contains(",") {
            let parts = number.split(separator: ",")
            if parts.count == 2, parts[1].count <= 2 {
                number = number.replacingOccurrences(of: ",", with: ".")
            } else {
                number = number.replacingOccurrences(of: ",", with: "")
            }
        }

        // Reine Tausenderpunkte entfernen (1.850 → 850-Gruppen mit 3 Stellen).
        if number.contains(".") {
            let parts = number.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            let isThousands = parts.count > 2
                || (parts.count == 2 && parts[1].count == 3 && parts[0].count == 3)
                || (parts.count == 2 && parts[1].count == 3 && parts[0].count > 1 && parts[0].count <= 3 && Double(parts.joined(separator: "")) ?? 0 >= 1000)
            if isThousands {
                number = parts.joined()
            }
        }

        guard let value = Double(number.replacingOccurrences(of: ",", with: ".")) else { return nil }
        if value == value.rounded(), abs(value) < 10_000_000 {
            return "\(Int(value)) \(symbol)"
        }
        return String(format: "%.2f %@", value, symbol)
    }

    // MARK: Häufige Begriffe

    private static let stopwords: Set<String> = [
        "und", "oder", "der", "die", "das", "den", "dem", "des", "ein", "eine",
        "einem", "einen", "einer", "eines", "im", "am", "an", "auf", "aus",
        "bei", "mit", "nach", "von", "vom", "zu", "zum", "zur", "für", "über",
        "unter", "vor", "durch", "um", "bis", "ist", "sind", "war", "wird",
        "werden", "wurde", "wurden", "hat", "haben", "kann", "soll", "muss",
        "nicht", "noch", "nur", "schon", "auch", "als", "wie", "wir", "sie",
        "er", "es", "ich", "ihr", "ihre", "sein", "seine", "damit", "sowie",
        "diese", "dieser", "dieses", "alle", "pro", "je", "ohne", "gegen",
        "bzw", "etc", "seite", "seiten", "datum", "herr", "frau", "bitte",
        "hier", "hiermit", "sehr", "mehr", "mehrere", "dann", "wenn", "sind",
        "the", "and", "for", "with", "from", "this", "that", "are", "was",
        "were", "not", "you", "your", "our", "their", "has", "have", "had",
        "will", "would", "can", "could", "should", "page", "date"
    ]

    private static func frequentTerms(in text: String, needed: Int) -> [String] {
        guard needed > 0 else { return [] }

        var counts: [String: Int] = [:]
        var originals: [String: String] = [:]

        let tokens = text.split(whereSeparator: { !($0.isLetter || $0.isNumber) })
        for token in tokens {
            let word = String(token)
            // Nur reine Begriffe ohne Ziffern – Zahlen kommen über die
            // Beträge und Rechnungsnummern in die Vorschläge.
            guard word.count >= 4, word.allSatisfy({ $0.isLetter }) else { continue }
            let lower = word.lowercased()
            guard !stopwords.contains(lower) else { continue }
            counts[lower, default: 0] += 1
            // Bevorzugt die capitalized-Form merken (Firmen- und Fachbegriffe).
            if originals[lower] == nil || word.first?.isUppercase == true {
                originals[lower] = word
            }
        }

        return counts
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                return lhs.key < rhs.key
            }
            .prefix(needed)
            .compactMap { originals[$0.key] ?? $0.key }
    }

    // MARK: Regex-Hilfe

    private static func captures(of pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            (1..<match.numberOfRanges).compactMap { index in
                guard match.range(at: index).location != NSNotFound else { return nil }
                return ns.substring(with: match.range(at: index))
            }
        }
    }
}

// MARK: - Fließendes Chip-Layout

/// Legt Chips zeilenweise an wie Text und bricht am Zeilenende um –
/// für die antippbaren Schlagwort-Vorschläge im Formular.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}