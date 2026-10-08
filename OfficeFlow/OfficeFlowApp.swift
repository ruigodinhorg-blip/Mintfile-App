//
//  OfficeFlowApp.swift
//  OfficeFlow
//
//  Created by Neel Makhecha on 9/5/25.
//

import SwiftUI
import SwiftData

@main
struct OfficeFlowApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema([
            OfficeDocument.self,
            DocumentAttachment.self,
            DocumentCategory.self,
            Letter.self,
            LetterContact.self
        ])
        // iCloud-Synchronisierung über CloudKit, wenn ein iCloud-Konto verfügbar ist.
        let hasICloud = FileManager.default.ubiquityIdentityToken != nil
        var resolved: ModelContainer?
        if hasICloud {
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)]
            )
        }
        if resolved == nil {
            // Fallback: lokale Speicherung ohne Synchronisierung.
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema)]
            )
        }
        if resolved == nil {
            // Letzter Fallback: reiner In-Memory-Speicher, damit die App immer startet.
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
            )
        }
        container = resolved!
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
