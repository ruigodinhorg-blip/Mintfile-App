//
//  DocumentBackup.swift
//  OfficeFlow
//

import Foundation
import ZIPFoundation

// MARK: - Backup als ZIP exportieren

/// Erzeugt ein vollständiges Backup aller Dokumente als ZIP-Datei:
/// Pro Dokument ein eigener Ordner mit dem PDF-Export (inkl. Notiz-
/// Historie) und allen Anhängen (Scans/Fotos und PDF-Anhänge) sowie
/// einer CSV-Übersicht mit Titel, Aktenzeichen, Kategorie, Status,
/// Schlagwörtern, Fälligkeit und Ablageort.
enum DocumentBackupBuilder {

    /// Erstellt die ZIP-Datei und liefert ihre URL im temporären
    /// Verzeichnis. `nil`, wenn kein Dokument vorhanden ist oder das
    /// Packen fehlschlägt.
    static func makeBackupZIP(for documents: [OfficeDocument]) -> URL? {
        guard !documents.isEmpty else { return nil }

        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("Mintfile-Backup-\(UUID().uuidString)", isDirectory: true)
        let backupURL = workDirectory
            .appendingPathComponent("Mintfile-Backup-\(Self.stamp()).zip")

        do {
            try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: workDirectory) }

            let folder = workDirectory.appendingPathComponent("Dokumente", isDirectory: true)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

            var csvRows: [String] = [Self.csvHeader]

            // Dokumente alphabetisch nach Aktenzeichen bzw. Titel ordnen,
            // damit die Backup-Ordner in einer stabilen Reihenfolge liegen.
            let ordered = documents.sorted {
                if $0.fileNumber.isEmpty != $1.fileNumber.isEmpty {
                    return !$0.fileNumber.isEmpty
                }
                if $0.fileNumber != $1.fileNumber {
                    return $0.fileNumber.localizedStandardCompare($1.fileNumber) == .orderedAscending
                }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }

            var usedFolderNames = Set<String>()

            for doc in ordered {
                let docFolder = folder.appendingPathComponent(
                    Self.folderName(for: doc, usedNames: &usedFolderNames),
                    isDirectory: true)
                try fileManager.createDirectory(at: docFolder, withIntermediateDirectories: true)

                // PDF-Export des Dokuments (inkl. Kommentare).
                if let pdf = DocumentPDFComposer.makePDF(for: [doc]),
                   let data = try? Data(contentsOf: pdf) {
                    try data.write(to: docFolder.appendingPathComponent("Dokument.pdf"))
                    try? fileManager.removeItem(at: pdf)
                }

                // Alle Anhänge in Seitenfolge: Scans/Fotos als JPG,
                // PDF-Anhänge als PDF.
                for (index, attachment) in doc.attachmentList.enumerated() {
                    let name = String(format: "Anhang-%02d", index + 1)
                    if attachment.isPDF {
                        try attachment.pdfData
                            .write(to: docFolder.appendingPathComponent("\(name).pdf"))
                    } else {
                        try attachment.imageData
                            .write(to: docFolder.appendingPathComponent("\(name).jpg"))
                    }
                }

                csvRows.append(Self.csvRow(for: doc))
            }

            // CSV-Übersicht aller Dokumente (UTF-8 mit BOM, damit Excel
            // Umlaute korrekt anzeigt).
            let csv = Self.csvBOM + csvRows.joined(separator: "\r\n")
            try csv.data(using: .utf8)?
                .write(to: workDirectory.appendingPathComponent("Dokumente.csv"))

            try fileManager.zipItem(at: workDirectory, to: backupURL, compressionMethod: .deflate)
            return backupURL
        } catch {
            try? fileManager.removeItem(at: workDirectory)
            try? fileManager.removeItem(at: backupURL)
            return nil
        }
    }

    // MARK: Hilfsfunktionen

    /// Zeitschlange für den Dateinamen, z. B. "2026-05-18_14-30".
    private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm"
        return formatter.string(from: Date())
    }

    /// Dateisicherer Ordnername pro Dokument: Aktenzeichen + Titel
    /// (ohne Aktenzeichen-Verweis), ohne Doppelungen im Backup.
    private static func folderName(for doc: OfficeDocument, usedNames: inout Set<String>) -> String {
        var name = doc.title
            .replacingOccurrences(of: "[/\\\\?%*:|\"<>\\n\\r\\t]", with: "-", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = "Dokument" }
        if name.count > 60 { name = String(name.prefix(60)).trimmingCharacters(in: .whitespacesAndNewlines) }
        if !doc.fileNumber.isEmpty {
            name = "\(doc.fileNumber) \(name)"
        }
        var candidate = name
        var counter = 2
        while usedNames.contains(candidate.lowercased()) {
            candidate = "\(name) (\(counter))"
            counter += 1
        }
        usedNames.insert(candidate.lowercased())
        return candidate
    }

    // MARK: CSV

    private static let csvHeader =
        "Titel;Aktenzeichen;Kategorie;Status;Schlagwörter;Fälligkeit;Ablageort"

    /// UTF-8-Byte-Order-Mark für Excel-kompatible Umlaute.
    private static let csvBOM = "\u{FEFF}"

    /// Eine CSV-Zeile mit den Eckdaten eines Dokuments.
    private static func csvRow(for doc: OfficeDocument) -> String {
        let fields: [String] = [
            doc.title,
            doc.fileNumber,
            doc.category.name,
            doc.status.rawValue,
            doc.tags.joined(separator: ", "),
            doc.dueDate.map { Self.dateFormat.string(from: $0) } ?? "",
            doc.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        ]
        return fields.map(Self.csvEscape).joined(separator: ";")
    }

    /// Datum im deutschen Kurzformat, z. B. "18.05.2026".
    private static let dateFormat: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter
    }()

    /// CSV-Escaping: Felder in Anführungszeichen, doppelte Anführungs-
    /// zeichen im Text verdoppeln.
    private static func csvEscape(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}