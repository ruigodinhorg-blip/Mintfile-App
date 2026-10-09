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
    private static let lastStepKey = "officeflow.launchStep"
    private static let crashStepKey = "officeflow.crashStep"
    private static let emergencyModeKey = "officeflow.emergencyMode"
    private static let inMemoryModeKey = "officeflow.inMemoryMode"

    let container: ModelContainer

    init() {
        let defaults = UserDefaults.standard
        // Wenn der Marker vom letzten Start noch vorhanden ist, ist die App
        // beim letzten Öffnen abgestürzt – dann starten wir vorsichtig.
        let crashedLastLaunch = defaults.bool(forKey: Self.crashMarkerKey)

        // Merken, an welcher Stelle der letzte Start endete. Die App zeigt
        // diesen Schritt beim nächsten Start als Diagnose-Hinweis an, damit
        // die Absturzstelle eingegrenzt werden kann.
        if crashedLastLaunch {
            let previous = defaults.string(forKey: Self.lastStepKey) ?? "start"
            defaults.set(previous, forKey: Self.crashStepKey)
        }
        // Marker für diesen Start setzen; wird nach erfolgreichem Öffnen entfernt.
        defaults.set(true, forKey: Self.crashMarkerKey)
        defaults.set("start", forKey: Self.lastStepKey)

        // Zähler aufeinanderfolgender Absturz-Starts. Er steuert die Eskalation:
        // 0–1  normaler Start (zunächst ohne iCloud-Sync)
        // 2–3  Start mit reinem In-Memory-Speicher (Datenbankdatei wird umgangen)
        // ab 4 Notmodus: minimale Datenstruktur + Not-Bildschirm mit Diagnose
        let crashStreak = crashedLastLaunch
            ? defaults.integer(forKey: Self.crashStreakKey) + 1
            : 0
        defaults.set(crashStreak, forKey: Self.crashStreakKey)

        let useInMemory = crashStreak >= 2
        let emergencyMode = crashStreak >= 4
        defaults.set(useInMemory && !emergencyMode, forKey: Self.inMemoryModeKey)
        defaults.set(emergencyMode, forKey: Self.emergencyModeKey)

        if crashStreak >= 2, defaults.bool(forKey: Self.usedCloudKitKey) {
            defaults.set(true, forKey: Self.cloudKitDisabledKey)
        }

        if emergencyMode {
            // Datenbankdatei zurücksetzen, damit der nächste normale Start
            // wieder eine frische, intakte Datenbank aufbauen kann.
            Self.removeDefaultStore()
        }

        // Synchronisierung erst einschalten, wenn die App auf diesem Gerät
        // bereits mindestens einmal erfolgreich gelaufen ist – und niemals
        // direkt nach einem Absturz (Safe-Mode-Start ohne Sync).
        let syncEnabled = !defaults.bool(forKey: Self.cloudKitDisabledKey)
            && !crashedLastLaunch
            && defaults.bool(forKey: Self.launchOKKey)
            && FileManager.default.ubiquityIdentityToken != nil

        defaults.set("schema", forKey: Self.lastStepKey)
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
        if resolved == nil, !useInMemory {
            // Lokale Speicherung ohne Synchronisierung.
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema)]
            )
        }
        if resolved == nil {
            // In-Memory-Speicher: umgeht die Datenbankdatei vollständig,
            // damit die App auch bei einer beschädigten Datei startet.
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
            )
        }
        defaults.set(usedCloudKit, forKey: Self.usedCloudKitKey)
        if resolved == nil {
            // Sollte theoretisch nie eintreten: In-Memory-Container als
            // letztes Auffangnetz, damit die App niemals am Start scheitert.
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
            )
        }
        container = resolved ?? (try! ModelContainer(
            for: Schema([OfficeDocument.self]),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        ))
        defaults.set("container", forKey: Self.lastStepKey)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if UserDefaults.standard.bool(forKey: Self.emergencyModeKey) {
                    EmergencyView()
                } else {
                    ContentView()
                }
            }
            .modelContainer(container)
        }
    }

    /// Löscht die Standard-SwiftData-Datenbank (inkl. WAL/SHM und
    /// CloudKit-Zusatzdateien), um eine nicht mehr öffnenbare Datenbank
    /// zurückzusetzen.
    private static func removeDefaultStore() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard let support else { return }
        let storeURL = support.appendingPathComponent("default.store")
        let suffixes = ["", "-wal", "-shm", "-ckAsset"]
        for suffix in suffixes {
            let url = URL(fileURLWithPath: storeURL.path + suffix)
            try? FileManager.default.removeItem(at: url)
        }
    }
}
