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
        do {
            // iCloud-Synchronisierung über CloudKit, wenn verfügbar.
            let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // Fallback: lokale Speicherung ohne Synchronisierung.
            container = try! ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema)]
            )
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
