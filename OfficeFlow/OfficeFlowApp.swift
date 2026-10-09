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
    private static let launchOKKey = "officeflow.didLaunchOK"
    private static let usedCloudKitKey = "officeflow.usedCloudKit"
    private static let cloudKitDisabledKey = "officeflow.cloudKitDisabled"
    private static let crashStreakKey = "officeflow.crashStreak"

    let container: ModelContainer

    init() {
        let defaults = UserDefaults.standard
        // Wenn der Marker vom letzten Start noch vorhanden ist, ist die App
        // beim letzten Öffnen abgestürzt – dann starten wir vorsichtig.
        let crashedLastLaunch = defaults.bool(forKey: Self.crashMarkerKey)
        // Marker für diesen Start setzen; wird nach erfolgreichem Öffnen entfernt.
        defaults.set(true, forKey: Self.crashMarkerKey)

        // Zähler aufeinanderfolgender Absturz-Starts. Zwei Abstürze hintereinander
        // bedeuten in der Regel: Der Start mit aktiver iCloud-Synchronisierung
        // ist das Problem – dann bleibt der Sync dauerhaft aus.
        let crashStreak = crashedLastLaunch
            ? defaults.integer(forKey: Self.crashStreakKey) + 1
            : 0
        defaults.set(crashStreak, forKey: Self.crashStreakKey)

        if crashStreak >= 2, defaults.bool(forKey: Self.usedCloudKitKey) {
            defaults.set(true, forKey: Self.cloudKitDisabledKey)
        }

        // Synchronisierung erst einschalten, wenn die App auf diesem Gerät
        // bereits mindestens einmal erfolgreich gelaufen ist – und niemals
        // direkt nach einem Absturz (Safe-Mode-Start ohne Sync).
        let syncEnabled = !defaults.bool(forKey: Self.cloudKitDisabledKey)
            && !crashedLastLaunch
            && defaults.bool(forKey: Self.launchOKKey)
            && FileManager.default.ubiquityIdentityToken != nil

        let schema = Schema([
            OfficeDocument.self,
            DocumentAttachment.self,
            DocumentCategory.self,
            Letter.self,
            LetterContact.self,
            DocumentTemplate.self
        ])

        var resolved: ModelContainer?
        var usedCloudKit = false

        if syncEnabled {
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)]
            )
            usedCloudKit = (resolved != nil)
        }
        if resolved == nil {
            // Lokale Speicherung ohne Synchronisierung.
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
        defaults.set(usedCloudKit, forKey: Self.usedCloudKitKey)
        container = resolved!
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(container)
    }
}
