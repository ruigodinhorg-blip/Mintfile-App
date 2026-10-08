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
    private static let crashMarkerKey = "officeflow.launchCrashed"

    let container: ModelContainer

    init() {
        let defaults = UserDefaults.standard
        // Wenn der Marker vom letzten Start noch vorhanden ist, ist die App
        // beim letzten Öffnen abgestürzt – dann starten wir vorsichtig.
        let crashedLastLaunch = defaults.bool(forKey: Self.crashMarkerKey)
        // Marker für diesen Start setzen; wird nach erfolgreichem Öffnen entfernt.
        defaults.set(true, forKey: Self.crashMarkerKey)

        let schema = Schema([
            OfficeDocument.self,
            DocumentAttachment.self,
            DocumentCategory.self,
            Letter.self,
            LetterContact.self
        ])

        var resolved: ModelContainer?

        // iCloud-Synchronisierung über CloudKit – aber nicht im abgesicherten
        // Modus nach einem Absturz, damit die App garantiert startet.
        if !crashedLastLaunch,
           FileManager.default.ubiquityIdentityToken != nil {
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
