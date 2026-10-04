//
//  Models.swift
//  OfficeFlow
//

import Foundation
import SwiftUI
import SwiftData
import UIKit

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

@Model
final class OfficeDocument {
    var title: String
    var documentContent: String
    var categoryRaw: String
    var statusRaw: String
    var tags: [String]
    var dueDate: Date?
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \DocumentAttachment.document)
    var attachments: [DocumentAttachment] = []

    var category: Category { Category(rawValue: categoryRaw) ?? .sonstiges }
    var status: DocStatus { DocStatus(rawValue: statusRaw) ?? .neu }

    var isOverdue: Bool {
        guard let due = dueDate else { return false }
        return due < Calendar.current.startOfDay(for: Date())
            && status != .archiviert && status != .genehmigt
    }

    init(title: String,
         documentContent: String,
         categoryRaw: String,
         statusRaw: String,
         tags: [String],
         dueDate: Date?,
         createdAt: Date,
         updatedAt: Date) {
        self.title = title
        self.documentContent = documentContent
        self.categoryRaw = categoryRaw
        self.statusRaw = statusRaw
        self.tags = tags
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.attachments = []
    }
}

@Model
final class DocumentAttachment {
    var imageData: Data
    var createdAt: Date
    var document: OfficeDocument?

    init(imageData: Data, createdAt: Date = Date(), document: OfficeDocument? = nil) {
        self.imageData = imageData
        self.createdAt = createdAt
        self.document = document
    }

    var image: UIImage? {
        UIImage(data: imageData)
    }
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
}
