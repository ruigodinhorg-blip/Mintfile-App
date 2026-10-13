//
//  WidgetSnapshotStore.swift
//  OfficeFlow
//
//  Schreibt einen kompakten Fälligkeiten-Schnappschuss in den gemeinsam
//  genutzten App-Group-Container, aus dem das Homescreen-Widget liest.
//

import Foundation
import WidgetKit

// MARK: - Datenschnappschuss (identisch zum Widget)

struct WidgetDueItem: Codable {
    let title: String
    let dateText: String
    let dueInDays: Int
}

struct WidgetDueSnapshot: Codable {
    var dueCount: Int = 0
    var items: [WidgetDueItem] = []
    var savedAt: Date = Date()
}

/// Datei im gemeinsamen App-Group-Container (das Widget liest dieselbe Datei).
enum WidgetSnapshotFile {
    static let appGroupID = "group.com.organizationName.OfficeFlow.shared"

    static var url: URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupID
        )?.appendingPathComponent("due-widget.json")
    }
}

/// Erstellt den Schnappschuss für das Startbildschirm-Widget: Anzahl der
/// fälligen Dokumente (ohne Papierkorb, ohne Erledigte) und die nächsten
/// Fälligkeiten mit Titel und Datum.
enum DueWidgetSnapshot {

    static func refresh(documents: [OfficeDocument]) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        let dueDocs: [(OfficeDocument, Date)] = documents
            .filter { !$0.isDeleted }
            .compactMap { doc -> (OfficeDocument, Date)? in
                guard let due = doc.dueDate,
                      doc.status != .archiviert,
                      doc.status != .genehmigt
                else { return nil }
                return (doc, due)
            }
            .sorted { $0.1 < $1.1 }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "d.MM.yyyy"

        let items = dueDocs.prefix(5).map { doc, due -> WidgetDueItem in
            let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: due)).day ?? 0
            return WidgetDueItem(title: doc.title,
                                 dateText: formatter.string(from: due),
                                 dueInDays: days)
        }

        let snapshot = WidgetDueSnapshot(dueCount: dueDocs.count,
                                         items: Array(items),
                                         savedAt: Date())

        guard let url = WidgetSnapshotFile.url else { return }
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: url, options: [.atomic])
        }
        // Das Widget sofort über die neuen Daten informieren.
        WidgetCenter.shared.reloadAllTimelines()
    }
}