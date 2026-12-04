//
//  Models.swift
//  OfficeFlow
//

import Foundation
import SwiftUI
import SwiftData
import UIKit
import Vision

enum DocStatus: String, CaseIterable, Codable, Identifiable {
    case neu = "Neu"
    case inBearbeitung = "In Bearbeitung"
    case genehmigt = "Genehmigt"
    case archiviert = "Archiviert"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .neu: return .blue
        case .inBearbeitung: return .orange
        case .genehmigt: return .green
        case .archiviert: return .gray
        }
    }

    var icon: String {
        switch self {
        case .neu: return "sparkles"
        case .inBearbeitung: return "pencil.circle"
        case .genehmigt: return "checkmark.seal"
        case .archiviert: return "archivebox"
        }
    }
}

enum Category: String, CaseIterable, Codable, Identifiable {
    case vertraege = "Verträge"
    case rechnungen = "Rechnungen"
    case protokolle = "Protokolle"
    case berichte = "Berichte"
    case sonstiges = "Sonstiges"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .vertraege: return "doc.text.fill"
        case .rechnungen: return "banknote.fill"
        case .protokolle: return "square.and.pencil"
        case .berichte: return "chart.bar.fill"
        case .sonstiges: return "tray.fill"
        }
    }

    var color: Color {
        switch self {
        case .vertraege: return .indigo
        case .rechnungen: return .orange
        case .protokolle: return .teal
        case .berichte: return .purple
        case .sonstiges: return .gray
        }
    }
}

// MARK: - Wiederkehrende Fälligkeiten

/// Intervall, in dem eine Pflicht erneut fällig wird (z. B. Miete monatlich,
/// Versicherungen jährlich). Wird ein solches Dokument genehmigt oder
/// archiviert, legt die App automatisch das nächste Dokument an.
enum RecurrenceRule: String, Codable, CaseIterable, Identifiable {
    case weekly = "Wöchentlich"
    case monthly = "Monatlich"
    case yearly = "Jährlich"

    var id: String { rawValue }

    /// Um wie viel die Fälligkeit beim nächsten Eintrag verschoben wird.
    /// Calendar.date(byAdding:) kümmert sich automatisch um Sonderfälle
    /// wie Monatsenden (31.1. → 28./29.2.).
    var shift: (component: Calendar.Component, value: Int) {
        switch self {
        case .weekly: return (.day, 7)
        case .monthly: return (.month, 1)
        case .yearly: return (.year, 1)
        }
    }
}

// MARK: - Dokument-Kommentare

/// Ein zeitstempelbezogener Notizeintrag am Dokument, z. B. "Kollegen am
/// 12.10. vorgelegt". Wird als Teil des Dokuments gespeichert und über
/// iCloud mit synchronisiert.
struct DocumentComment: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var text: String = ""
    var createdAt: Date = Date()

    init(text: String, createdAt: Date = Date()) {
        self.id = UUID()
        self.text = text
        self.createdAt = createdAt
    }
}

// MARK: - Zahlungsplan

/// Eine geplante oder bereits geleistete Zahlung im Zahlungsplan eines
/// Dokuments (z. B. Anzahlung und Restbetrag eines Vertrags).
struct PaymentPlanEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    /// Geplantes Zahlungsdatum – reine Orientierung, ohne Erinnerung.
    var dueDate: Date?
    var isPaid: Bool = false
    /// Freie Notiz, z. B. Kontoverbindung oder Rechnungsnummer.
    var note: String = ""

    init(id: UUID = UUID(),
         title: String = "",
         amount: Double = 0,
         dueDate: Date? = nil,
         isPaid: Bool = false,
         note: String = "") {
        self.id = id
        self.title = title
        self.amount = amount
        self.dueDate = dueDate
        self.isPaid = isPaid
        self.note = note
    }
}

/// Der Zahlungsplan eines Dokuments: Budget des Projekts/Vertrags und die
/// geplanten Zahlungen. Wird codiert am Dokument gespeichert und über
/// iCloud synchronisiert.
struct PaymentPlan: Codable, Equatable {
    var budget: Double = 0
    var entries: [PaymentPlanEntry] = []

    var plannedTotal: Double { entries.reduce(0) { $0 + $1.amount } }
    var paidTotal: Double {
        entries.filter { $0.isPaid }.reduce(0) { $0 + $1.amount }
    }
    var openTotal: Double { max(0, plannedTotal - paidTotal) }
}

@Model
final class OfficeDocument {
    var title: String = ""
    var documentContent: String = ""
    var categoryRaw: String = Category.sonstiges.rawValue
    var statusRaw: String = DocStatus.neu.rawValue
    var tags: [String] = []
    var dueDate: Date?
    /// Wiederkehrende Fälligkeit: gesetzt, wenn das Dokument nach dem
    /// Erledigen (Genehmigt/Archiviert) automatisch neu angelegt wird soll.
    var recurrenceRaw: String?
    var reminderEnabled: Bool = false
    var reminderID: String = UUID().uuidString
    /// Favorit: wichtige Dokumente werden im Schnellzugriff auf dem
    /// Startbildschirm gesammelt und sind mit einem Tipp wieder erreichbar.
    var isFavorite: Bool = false
    /// Papierkorb: Zeitpunkt, zu dem das Dokument gelöscht wurde. Solange
    /// gesetzt (30 Tage lang), liegt das Dokument im Papierkorb und ist
    /// dort wiederherstellbar; danach wird es endgültig entfernt.
    var deletedAt: Date?
    /// Aktenzeichen: fortlaufende Nummer im Format JJJJ-NNN (z. B.
    /// "2026-047"), die beim Anlegen automatisch vergeben wird. Erscheint
    /// im Detail und in der Liste, ist in der Volltextsuche einbezogen und
    /// wird mit dem Dokument synchronisiert. Kopien erhalten keins.
    var fileNumber: String = ""
    /// Physischer Ablageort des Papieroriginals (z. B. "Schrank B,
    /// Ordner 12"). Freier Text, erscheint im Detail und in der Liste,
    /// ist durchsuchbar und filterbar und wird synchronisiert.
    var storageLocation: String = ""
    /// Eindeutige, stabile Identität des Dokuments – Grundlage der
    /// Verknüpfungen zwischen Dokumenten, auch über iCloud hinweg.
    var documentID: UUID = UUID()
    /// Verknüpfte Dokumente: die documentIDs der miteinander verknüpften
    /// Dokumente. Beidseitig gepflegt und mit dem Dokument synchronisiert.
    var linkedDocumentIDs: [UUID] = []
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    var updatedAt: Date = Date(timeIntervalSince1970: 0)
    /// Notiz-Historie: zeitstempelbezogene Kommentare am Dokument
    /// (z. B. "Kollegen am 12.10. vorgelegt"). Neuere Einträge oben.
    var comments: [DocumentComment] = []
    /// Zahlungsplan: Budget und geplante Zahlungen, codiert gespeichert
    /// (optional und ohne Standardwert, damit die iCloud-Synchronisierung
    /// bestehende Dokumente ohne Neu-Anlage übernehmen kann).
    var paymentPlanData: Data?
    // Für die iCloud-Synchronisierung muss jede Beziehung optional sein und
    // einen Inversen-Partner haben – daher die optionale Liste hier.
    @Relationship(deleteRule: .cascade, inverse: \DocumentAttachment.document)
    var attachments: [DocumentAttachment]? = []

    var attachmentList: [DocumentAttachment] {
        (attachments ?? []).sorted {
            if $0.orderIndex != $1.orderIndex { return $0.orderIndex < $1.orderIndex }
            return $0.createdAt < $1.createdAt
        }
    }

    /// Kommentare der Historie, neueste zuerst.
    var commentList: [DocumentComment] {
        comments.sorted { $0.createdAt > $1.createdAt }
    }

    /// Zahlungsplan des Dokuments (Budget und geplante Zahlungen).
    var paymentPlan: PaymentPlan? {
        get {
            guard let data = paymentPlanData else { return nil }
            return try? JSONDecoder().decode(PaymentPlan.self, from: data)
        }
        set {
            paymentPlanData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }

    // Der Inverse wird auf DocumentCategory.documents deklariert.
    var categoryRef: DocumentCategory?

    var recurrence: RecurrenceRule? {
        get { recurrenceRaw.flatMap(RecurrenceRule.init(rawValue:)) }
        set { recurrenceRaw = newValue?.rawValue }
    }

    var category: DocCategory {
        if let ref = categoryRef { return .custom(ref) }
        return .builtIn(Category(rawValue: categoryRaw) ?? .sonstiges)
    }
    var status: DocStatus { DocStatus(rawValue: statusRaw) ?? .neu }

    var isOverdue: Bool {
        guard let due = dueDate else { return false }
        return due < Calendar.current.startOfDay(for: Date())
            && status != .archiviert && status != .genehmigt
    }

    var isDeleted: Bool { deletedAt != nil }

    /// Wie viele Tage das Dokument noch im Papierkorb bleibt, bevor es
    /// endgültig gelöscht wird.
    var daysRemainingInTrash: Int {
        guard let deletedAt else { return 0 }
        let days = Calendar.current.dateComponents([.day], from: deletedAt, to: Date()).day ?? 0
        return max(0, 30 - days)
    }

    init(title: String,
         documentContent: String,
         categoryRaw: String,
         statusRaw: String,
         tags: [String],
         dueDate: Date?,
         createdAt: Date,
         updatedAt: Date,
         categoryRef: DocumentCategory? = nil) {
        self.title = title
        self.documentContent = documentContent
        self.categoryRaw = categoryRaw
        self.statusRaw = statusRaw
        self.tags = tags
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.attachments = []
        self.categoryRef = categoryRef
    }
}

// MARK: - Aktenzeichen

/// Vergibt fortlaufende Aktenzeichen im Format JJJJ-NNN (z. B. "2026-047").
/// Die Nummer wird aus dem höchsten vergebenen Wert des laufenden Jahres
/// im Datenbestand abgeleitet und beim Anlegen eines Dokuments gesetzt.
enum DocumentNumbering {
    @MainActor
    static func nextNumber(in context: ModelContext) -> String {
        let year = Calendar.current.component(.year, from: Date())
        let prefix = "\(year)-"
        let all = (try? context.fetch(FetchDescriptor<OfficeDocument>())) ?? []
        let used = all.compactMap { doc -> Int? in
            guard doc.fileNumber.hasPrefix(prefix) else { return nil }
            return Int(doc.fileNumber.dropFirst(prefix.count))
        }
        return String(format: "%@%03d", prefix, (used.max() ?? 0) + 1)
    }
}

enum RecurringDue {
    /// Legt das nächste Dokument einer wiederkehrenden Pflicht an: gleicher
    /// Titel, Inhalt, Kategorie und Schlagwörter, Fälligkeit um das Intervall
    /// der Wiederholung verschoben, Status wieder auf „Neu". Die Wiederholung
    /// selbst wandert mit, damit die Kette weiterläuft.
    @MainActor
    static func createNextDocument(for document: OfficeDocument, in context: ModelContext) -> OfficeDocument? {
        guard let rule = document.recurrence,
              let due = document.dueDate,
              let nextDue = Calendar.current.date(byAdding: rule.shift.component, value: rule.shift.value, to: due)
        else { return nil }

        let next = OfficeDocument(
            title: document.title,
            documentContent: document.documentContent,
            categoryRaw: document.categoryRaw,
            statusRaw: DocStatus.neu.rawValue,
            tags: document.tags,
            dueDate: nextDue,
            createdAt: Date(),
            updatedAt: Date()
        )
        next.recurrenceRaw = document.recurrenceRaw
        next.categoryRef = document.categoryRef
        // Auch die nächste Wiederholung bekommt ein eigenes Aktenzeichen.
        next.fileNumber = DocumentNumbering.nextNumber(in: context)
        context.insert(next)
        try? context.save()
        return next
    }
}

// MARK: - Verknüpfte Dokumente

/// Verknüpfungen zwischen Dokumenten: beidseitig gepflegt (wird A mit B
/// verknüpft, erscheint die Verknüpfung auch an B) und über die stabile
/// documentID synchronisiert. Identitäten ohne zugehöriges Dokument
/// (etwa nach endgültigem Löschen) werden beim Auflösen einfach übersprungen.
enum DocumentLinking {

    /// Verknüpft zwei Dokumente beidseitig.
    @MainActor
    static func link(_ document: OfficeDocument, with target: OfficeDocument, in context: ModelContext) {
        guard document.documentID != target.documentID else { return }

        if !document.linkedDocumentIDs.contains(target.documentID) {
            document.linkedDocumentIDs.append(target.documentID)
        }
        if !target.linkedDocumentIDs.contains(document.documentID) {
            target.linkedDocumentIDs.append(document.documentID)
        }
        document.updatedAt = Date()
        target.updatedAt = Date()
        try? context.save()
    }

    /// Löst die Verknüpfung zwischen zwei Dokumenten auf beiden Seiten.
    @MainActor
    static func unlink(_ document: OfficeDocument, from target: OfficeDocument, in context: ModelContext) {
        document.linkedDocumentIDs.removeAll { $0 == target.documentID }
        target.linkedDocumentIDs.removeAll { $0 == document.documentID }
        document.updatedAt = Date()
        target.updatedAt = Date()
        try? context.save()
    }

    /// Die aktuell verknüpften Dokumente (nicht im Papierkorb), alphabetisch.
    static func linkedDocuments(of document: OfficeDocument, in all: [OfficeDocument]) -> [OfficeDocument] {
        document.linkedDocumentIDs
            .compactMap { id in
                all.first { $0.documentID == id && !$0.isDeleted }
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Mögliche Verknüpfungspartner: alle anderen Dokumente im Datenbestand,
    /// die noch nicht mit dem Dokument verknüpft sind, alphabetisch.
    static func linkCandidates(for document: OfficeDocument, in all: [OfficeDocument]) -> [OfficeDocument] {
        all.filter { candidate in
            candidate.documentID != document.documentID
                && !candidate.isDeleted
                && !document.linkedDocumentIDs.contains(candidate.documentID)
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}

// MARK: - Dokument duplizieren

/// Legt eine 1:1-Kopie eines Dokuments an: Titel mit Zusatz "(Kopie)",
/// Kategorie, Schlagwörter, Inhalt, Fälligkeit und alle Anhänge in der
/// vorhandenen Seitenfolge. Die Kopie wird gespeichert und direkt geöffnet.
enum DocumentDuplicator {
    @MainActor
    static func duplicate(_ document: OfficeDocument, in context: ModelContext) -> OfficeDocument {
        let copy = OfficeDocument(
            title: "\(document.title) (Kopie)",
            documentContent: document.documentContent,
            categoryRaw: document.categoryRaw,
            statusRaw: document.statusRaw,
            tags: document.tags,
            dueDate: document.dueDate,
            createdAt: Date(),
            updatedAt: Date(),
            categoryRef: document.categoryRef
        )
        copy.recurrenceRaw = document.recurrenceRaw
        // Den Zahlungsplan (Budget und Zahlungen) mit in die Kopie übernehmen.
        copy.paymentPlanData = document.paymentPlanData
        context.insert(copy)

        // Anhänge inklusive erkanntem Text und Seitenreihenfolge übernehmen.
        for attachment in document.attachmentList {
            let attachmentCopy = DocumentAttachment(
                imageData: attachment.imageData,
                createdAt: Date(),
                document: copy,
                pdfData: attachment.pdfData
            )
            attachmentCopy.ocrText = attachment.ocrText
            attachmentCopy.orderIndex = attachment.orderIndex
            context.insert(attachmentCopy)
        }

        try? context.save()
        return copy
    }
}

// MARK: - Papierkorb

/// Gelöschte Dokumente wandern für 30 Tage in den Papierkorb und bleiben
/// dort ansehbar, wiederherstellbar und endgültig löschbar. Nach den
/// 30 Tagen werden sie automatisch endgültig entfernt.
enum TrashBin {

    /// Verschiebt ein Dokument in den Papierkorb und deaktiviert seine
    /// Erinnerung, damit keine Benachrichtigungen mehr kommen.
    @MainActor
    static func moveToTrash(_ doc: OfficeDocument, in context: ModelContext) {
        doc.deletedAt = Date()
        doc.reminderEnabled = false
        try? context.save()
        Task { await ReminderManager.cancel(for: doc) }
    }

    /// Holt ein Dokument zurück in die normale Ablage.
    @MainActor
    static func restore(_ doc: OfficeDocument, in context: ModelContext) {
        doc.deletedAt = nil
        try? context.save()
    }

    /// Entfernt ein Dokument endgültig – inklusive aller Anhänge.
    @MainActor
    static func deletePermanently(_ doc: OfficeDocument, in context: ModelContext) {
        Task { await ReminderManager.cancel(for: doc) }
        context.delete(doc)
        try? context.save()
    }

    /// Löscht alle Dokumente, deren 30-Tage-Frist abgelaufen ist. Läuft
    /// beim Öffnen der App und beim Öffnen des Papierkorbs.
    @MainActor
    static func purgeExpired(in context: ModelContext) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) else { return }
        let all = (try? context.fetch(FetchDescriptor<OfficeDocument>())) ?? []
        let expired = all.filter { doc in
            guard let deletedAt = doc.deletedAt else { return false }
            return deletedAt < cutoff
        }
        for doc in expired {
            Task { await ReminderManager.cancel(for: doc) }
            context.delete(doc)
        }
        if !expired.isEmpty {
            try? context.save()
        }
    }
}

@Model
final class DocumentAttachment {
    var imageData: Data = Data()
    /// PDF-Anhang (z. B. als PDF gespeicherte E-Mail). Leer = Foto/Scan.
    var pdfData: Data = Data()
    /// Durch On-Device-Texterkennung erkannter Inhalt des Scans/Fotos.
    /// Wird beim Anlegen des Anhangs ermittelt und macht gescannte Belege
    /// über die Volltextsuche auffindbar.
    var ocrText: String = ""
    /// Position in der Seitenfolge des Dokuments. Bestimmt die Reihenfolge
    /// in der Thumbnail-Galerie, im Vollbild-Viewer und im zusammenge-
    /// führten Anhang-PDF und wird mit dem Dokument synchronisiert.
    var orderIndex: Int = 0
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    var document: OfficeDocument?

    init(imageData: Data = Data(),
         createdAt: Date = Date(),
         document: OfficeDocument? = nil,
         pdfData: Data = Data()) {
        self.imageData = imageData
        self.createdAt = createdAt
        self.document = document
        self.pdfData = pdfData
    }

    var image: UIImage? {
        UIImage(data: imageData)
    }

    var isPDF: Bool { !pdfData.isEmpty }
}

enum AttachmentStore {
    /// Verkleinert ein ausgewähltes Foto und komprimiert es als JPEG,
    /// damit Anhänge platzsparend zusammen mit dem Dokument liegen.
    static func processedData(from rawData: Data, maxDimension: CGFloat = 1600) -> Data {
        guard let image = UIImage(data: rawData) else { return rawData }
        let size = image.size
        let longestSide = max(size.width, size.height)
        guard longestSide > 0 else { return rawData }

        let target: UIImage
        let scale = min(1, maxDimension / longestSide)
        if scale < 1 {
            let newSize = CGSize(width: size.width * scale, height: size.height * scale)
            let format = UIGraphicsImageRendererFormat.default()
            format.scale = 1
            target = UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }
        } else {
            target = image
        }
        return target.jpegData(compressionQuality: 0.85) ?? rawData
    }

    /// Speichert einen Anhang am Dokument und startet direkt die
    /// On-Device-Texterkennung: Der erkannte Text wird am Anhang
    /// gespeichert und macht den Scan über die Volltextsuche auffindbar.
    @MainActor
    static func storeAttachment(_ data: Data, for document: OfficeDocument?, in context: ModelContext) {
        let attachment = DocumentAttachment(imageData: data, document: document)
        // Neuer Anhang kommt ans Ende der Seitenfolge.
        attachment.orderIndex = document?.attachmentList.count ?? 0
        context.insert(attachment)
        try? context.save()

        Task { @MainActor in
            let text = await TextRecognition.recognizeText(in: data)
            guard !text.isEmpty else { return }
            attachment.ocrText = text
            if let document {
                document.updatedAt = Date()
            }
            try? context.save()
        }
    }

    /// Verschiebt einen Anhang an eine neue Position in der Seitenfolge:
    /// Alle Anhänge des Dokuments werden fortlaufend neu nummeriert.
    /// Die Ordnung gilt für Galerie, Vollbild-Viewer und PDF-Export und
    /// wird über SwiftData mit dem Dokument synchronisiert.
    @MainActor
    static func moveAttachment(_ attachment: DocumentAttachment, to targetIndex: Int, in document: OfficeDocument, context: ModelContext) {
        var list = document.attachmentList
        guard let currentIndex = list.firstIndex(where: { $0.persistentModelID == attachment.persistentModelID }),
              currentIndex != targetIndex else { return }

        list.remove(at: currentIndex)
        list.insert(attachment, at: min(targetIndex, list.count))

        for (index, item) in list.enumerated() {
            item.orderIndex = index
        }
        document.updatedAt = Date()
        try? context.save()
    }
}

// MARK: - Texterkennung (OCR)

/// On-Device-Texterkennung für Scans und Foto-Anhänge über das Vision-
/// Framework: Läuft vollständig lokal, ohne Server und ohne Datentransfer.
enum TextRecognition {
    /// Erkennt den Text auf einem Bild und liefert ihn zeilenweise.
    static func recognizeText(in data: Data) async -> String {
        guard let image = UIImage(data: data),
              let cgImage = image.cgImage else { return "" }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["de-DE", "en-US"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])

        let results: [VNRecognizedTextObservation]? = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                    continuation.resume(returning: request.results ?? [])
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }

        guard let results else { return "" }
        return results
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}

// MARK: - Eigene Kategorien

enum CategoryColorPalette {
    static let all: [(name: String, color: Color)] = [
        ("blau", .blue),
        ("grün", .green),
        ("orange", .orange),
        ("lila", .purple),
        ("rot", .red),
        ("türkis", .teal),
        ("indigo", .indigo),
        ("pink", .pink),
        ("gelb", .yellow),
        ("braun", .brown),
        ("mint", .mint),
        ("cyan", .cyan)
    ]

    static func color(for name: String) -> Color {
        all.first { $0.name == name }?.color ?? .gray
    }
}

enum CategoryIconPalette {
    static let all: [String] = [
        "folder.fill",
        "doc.text.fill",
        "banknote.fill",
        "graduationcap.fill",
        "heart.fill",
        "car.fill",
        "airplane",
        "briefcase.fill",
        "person.fill",
        "house.fill",
        "book.fill",
        "cart.fill",
        "phone.fill",
        "star.fill",
        "lock.fill",
        "calendar",
        "wrench.and.screwdriver.fill",
        "shippingbox.fill",
        "creditcard.fill",
        "building.2.fill",
        "square.and.pencil",
        "chart.bar.fill"
    ]
}

@Model
final class DocumentCategory {
    var name: String = ""
    var iconName: String = "folder.fill"
    var colorName: String = "blau"
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    @Relationship(deleteRule: .nullify, inverse: \OfficeDocument.categoryRef)
    var documents: [OfficeDocument]? = []
    @Relationship(deleteRule: .nullify, inverse: \DocumentTemplate.categoryRef)
    var templates: [DocumentTemplate]? = []

    init(name: String, iconName: String, colorName: String, createdAt: Date = Date()) {
        self.name = name
        self.iconName = iconName
        self.colorName = colorName
        self.createdAt = createdAt
    }

    var color: Color { CategoryColorPalette.color(for: colorName) }
}

/// Einheitliche Darstellung einer Kategorie – entweder eine fest
/// eingebauten Standard-Kategorie oder eine vom Nutzer angelegte.
enum DocCategory: Hashable {
    case builtIn(Category)
    case custom(DocumentCategory)

    var name: String {
        switch self {
        case .builtIn(let c): return c.rawValue
        case .custom(let c): return c.name
        }
    }

    var icon: String {
        switch self {
        case .builtIn(let c): return c.icon
        case .custom(let c): return c.iconName
        }
    }

    var color: Color {
        switch self {
        case .builtIn(let c): return c.color
        case .custom(let c): return c.color
        }
    }

    var isBuiltIn: Bool {
        if case .builtIn = self { return true }
        return false
    }

    var underlying: DocumentCategory? {
        if case .custom(let c) = self { return c }
        return nil
    }
}


// MARK: - Briefvorlage

/// Portoformate der Deutschen Post nach der neuen Frankierungsnorm
/// (Stand 2025) für das Porto-Feld auf dem Brief.
///
/// Neue Norm: Seit dem 1. Januar 2025 sind nur noch Briefmarken mit
/// Wertangabe (aufgedrucktem Euro-Betrag) gültig – Marken mit der alten
/// Code-Bezeichnung (z. B. „01") werden nicht mehr angenommen.
enum PostageFormat: String, CaseIterable, Identifiable {
    case standard = "Standard"
    case kompakt = "Kompakt"
    case gross = "Groß"
    case maxi = "Maxi"

    var id: String { rawValue }

    var price: String {
        switch self {
        case .standard: return "0,95 €"
        case .kompakt: return "1,25 €"
        case .gross: return "2,20 €"
        case .maxi: return "2,75 €"
        }
    }

    var info: String {
        switch self {
        case .standard: return "bis 20 g · max. 23,5 × 12,5 cm"
        case .kompakt: return "bis 50 g · max. 23,5 × 17,5 cm"
        case .gross: return "bis 500 g · max. C5 (22,9 × 16,2 cm)"
        case .maxi: return "bis 1.000 g · max. C4 (32,4 × 22,9 cm)"
        }
    }

    /// Hinweis zur neuen Frankierungsnorm für den Brief-Editor.
    static let normNote = "Neue Norm: Seit dem 1. Januar 2025 sind nur Briefmarken mit Wertangabe gültig. Auf dem Porto-Feld steht deshalb der Frankierwert in Euro."
}

@Model
final class Letter {
    var senderName: String = ""
    var senderAddress: String = ""
    var recipientAddress: String = ""
    var subject: String = ""
    var body: String = ""
    var postageFormat: String?
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    var displayTitle: String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let first = recipientAddress
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first.map(String.init) ?? ""
        return first.isEmpty ? "Brief" : first
    }

    var postage: PostageFormat? {
        get { postageFormat.flatMap(PostageFormat.init(rawValue:)) }
        set { postageFormat = newValue?.rawValue }
    }

    init(senderName: String = "",
         senderAddress: String = "",
         recipientAddress: String = "",
         subject: String = "",
         body: String = "",
         postageFormat: String? = nil,
         createdAt: Date = Date(),
         updatedAt: Date = Date()) {
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.recipientAddress = recipientAddress
        self.subject = subject
        self.body = body
        self.postageFormat = postageFormat
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}



// MARK: - Briefvorlagen (wiederverwendbare Briefe)

/// Eine wiederverwendbare Vorlage für wiederkehrende Briefe: Betreff,
/// Brieftext-Grundgerüst und Porto-Vorauswahl. Der Empfänger bleibt frei
/// und wird erst im Brief-Editor gewählt.
@Model
final class LetterTemplate {
    var name: String = ""
    var subject: String = ""
    var templateBody: String = ""
    var postageFormat: String?
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    var postage: PostageFormat? {
        get { postageFormat.flatMap(PostageFormat.init(rawValue:)) }
        set { postageFormat = newValue?.rawValue }
    }

    /// Erste Textzeile als Vorschau für die Liste.
    var preview: String {
        templateBody
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first.map(String.init) ?? ""
    }

    init(name: String = "",
         subject: String = "",
         templateBody: String = "",
         postageFormat: String? = nil,
         createdAt: Date = Date(),
         updatedAt: Date = Date()) {
        self.name = name
        self.subject = subject
        self.templateBody = templateBody
        self.postageFormat = postageFormat
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Adressbuch

/// Ein gespeicherter Empfänger für Briefe.
@Model
final class LetterContact {
    var name: String = ""
    var street: String = ""
    var postalCode: String = ""
    var city: String = ""
    var createdAt: Date = Date(timeIntervalSince1970: 0)

    init(name: String = "",
         street: String = "",
         postalCode: String = "",
         city: String = "",
         createdAt: Date = Date()) {
        self.name = name
        self.street = street
        self.postalCode = postalCode
        self.city = city
        self.createdAt = createdAt
    }

    /// "Lindenstraße 12, 50667 Köln" für die Liste.
    var addressLine: String {
        let place = [postalCode, city]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return [street, place]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    /// Mehrzeilige Adresse für den Briefkopf.
    var letterAddress: String {
        [name, street, [postalCode, city]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Initialen für den Avatar-Kreis, z. B. "MS".
    var initials: String {
        let words = name.split(separator: " ", omittingEmptySubsequences: true)
        guard let first = words.first else { return "?" }
        let second = words.count > 1 ? words[1] : nil
        let letters = String(first.prefix(1)) + (second.map { String($0.prefix(1)) } ?? "")
        return letters.uppercased()
    }
}

// MARK: - Dokumentvorlagen

/// Eine wiederverwendbare Vorlage für wiederkehrende Dokumente.
@Model
final class DocumentTemplate {
    var title: String = ""
    var templateContent: String = ""
    var categoryRaw: String = Category.sonstiges.rawValue
    var tags: [String] = []
    // Der Inverse wird auf DocumentCategory.templates deklariert.
    var categoryRef: DocumentCategory?
    var createdAt: Date = Date(timeIntervalSince1970: 0)
    var updatedAt: Date = Date(timeIntervalSince1970: 0)

    var category: DocCategory {
        if let ref = categoryRef { return .custom(ref) }
        return .builtIn(Category(rawValue: categoryRaw) ?? .sonstiges)
    }

    init(title: String,
         templateContent: String,
         categoryRaw: String,
         tags: [String],
         categoryRef: DocumentCategory? = nil,
         createdAt: Date = Date(),
         updatedAt: Date = Date()) {
        self.title = title
        self.templateContent = templateContent
        self.categoryRaw = categoryRaw
        self.tags = tags
        self.categoryRef = categoryRef
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
