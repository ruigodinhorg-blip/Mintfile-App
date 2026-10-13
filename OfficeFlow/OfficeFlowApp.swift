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
    // Der Prüfmodus (reiner Testbildschirm) ist nach erfolgreicher Diagnose
    // wieder deaktiviert – die App startet jetzt normal.
    private static let diagnosticBuild = false

    // Einmal-Marker für die reparierte Datenstruktur: setzt die Absturz-Zähler
    // und Sicherheitsstufen zurück, damit die App nach der Reparatur normal startet.
    private static let schemaFixKey = "officeflow.cloudKitSchemaFix"

    private static let crashMarkerKey = "officeflow.launchCrashed"
    private static let launchOKKey = "officeflow.didLaunchOK"
    private static let usedCloudKitKey = "officeflow.usedCloudKit"
    private static let cloudKitDisabledKey = "officeflow.cloudKitDisabled"
    private static let crashStreakKey = "officeflow.crashStreak"
    private static let lastStepKey = "officeflow.launchStep"
    private static let crashStepKey = "officeflow.crashStep"
    private static let emergencyModeKey = "officeflow.emergencyMode"
    private static let schemaVariantKey = "officeflow.schemaVariant"
    private static let preferredVariantKey = "officeflow.preferredVariant"

    private var container: ModelContainer?

    // Optionale App-Sperre: Gesperrt beim Start, falls aktiviert.
    @State private var isLocked = AppLockManager.isEnabled
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if Self.diagnosticBuild {
            var log = UserDefaults.standard.stringArray(forKey: "officeflow.launchLog") ?? []
            log.append("App-Initialisierung abgeschlossen (\(Self.timeStamp()))")
            if log.count > 40 { log = Array(log.suffix(40)) }
            UserDefaults.standard.set(log, forKey: "officeflow.launchLog")
            return
        }

        let defaults = UserDefaults.standard

        // Nach der Datenstruktur-Reparatur einmalig den Notbetrieb zurücksetzen,
        // damit die App wieder mit der vollen Datenstruktur startet.
        if !defaults.bool(forKey: Self.schemaFixKey) {
            defaults.set(true, forKey: Self.schemaFixKey)
            for key in [Self.crashMarkerKey, Self.crashStreakKey, Self.emergencyModeKey,
                        Self.schemaVariantKey, Self.preferredVariantKey, Self.cloudKitDisabledKey,
                        Self.lastStepKey, Self.crashStepKey] {
                defaults.removeObject(forKey: key)
            }
        }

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

        // Zähler aufeinanderfolgender Absturz-Starts. Er steuert die Eskalation
        // der Datenstruktur, bis die App wieder startet:
        // 0–1  komplett · 2–3 ohne Vorlagen · 4–5 ohne Vorlagen und Briefe
        // ab 6 minimal (Notmodus mit Diagnose-Bildschirm)
        let crashStreak = crashedLastLaunch
            ? defaults.integer(forKey: Self.crashStreakKey) + 1
            : 0
        defaults.set(crashStreak, forKey: Self.crashStreakKey)

        var variant: Int
        if crashStreak >= 6 {
            variant = 3
        } else if crashStreak >= 4 {
            variant = 2
        } else if crashStreak >= 2 {
            variant = 1
        } else {
            variant = 0
        }
        // Eine Variante, die zuletzt stabil lief, wird beibehalten.
        variant = max(variant, defaults.integer(forKey: Self.preferredVariantKey))
        let emergencyMode = variant >= 3
        defaults.set(variant, forKey: Self.schemaVariantKey)
        defaults.set(emergencyMode, forKey: Self.emergencyModeKey)

        if crashStreak >= 2, defaults.bool(forKey: Self.usedCloudKitKey) {
            defaults.set(true, forKey: Self.cloudKitDisabledKey)
        }

        if variant >= 3 {
            // Datenbankdatei zurücksetzen, damit der nächste normale Start
            // wieder eine frische, intakte Datenbank aufbauen kann.
            Self.removeDefaultStore()
        }

        // Synchronisierung erst einschalten, wenn die App auf diesem Gerät
        // bereits mindestens einmal erfolgreich gelaufen ist – und niemals
        // direkt nach einem Absturz (Safe-Mode-Start ohne Sync).
        let syncEnabled = variant == 0
            && !defaults.bool(forKey: Self.cloudKitDisabledKey)
            && !crashedLastLaunch
            && defaults.bool(forKey: Self.launchOKKey)
            && FileManager.default.ubiquityIdentityToken != nil

        defaults.set("schema", forKey: Self.lastStepKey)
        let schema: Schema
        switch variant {
        case 0:
            schema = Schema([
                OfficeDocument.self,
                DocumentAttachment.self,
                DocumentCategory.self,
                Letter.self,
                LetterTemplate.self,
                LetterContact.self,
                DocumentTemplate.self
            ])
        case 1:
            schema = Schema([
                OfficeDocument.self,
                DocumentAttachment.self,
                DocumentCategory.self,
                Letter.self,
                LetterContact.self
            ])
        case 2:
            schema = Schema([
                OfficeDocument.self,
                DocumentAttachment.self,
                DocumentCategory.self,
                LetterContact.self
            ])
        default:
            schema = Schema([OfficeDocument.self])
        }

        var resolved: ModelContainer?
        var usedCloudKit = false

        if syncEnabled {
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)]
            )
            usedCloudKit = (resolved != nil)
        }
        if resolved == nil, variant != 3 {
            if variant >= 1 {
                // Frische Datenbankdatei pro Sicherheitsstufe, damit die
                // reduzierte Datenstruktur nicht mit dem bestehenden,
                // vollständigen Speicher kollidiert. Die ursprüngliche Datei
                // bleibt erhalten und kann später wiederhergestellt werden.
                if let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let url = dir.appendingPathComponent("officeflow-v\(variant).store")
                    resolved = try? ModelContainer(
                        for: schema,
                        configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
                    )
                }
            } else {
                // Lokale Speicherung ohne Synchronisierung – bewusst ohne
                // CloudKit-Anbindung, damit die Datenstruktur-Prüfung von
                // iCloud den Start niemals blockieren kann.
                resolved = try? ModelContainer(
                    for: schema,
                    configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .none)]
                )
            }
        }
        if resolved == nil, variant == 0 {
            // Sicherheitsnetz: Lässt sich die bestehende Datenbankdatei mit
            // der neuen Struktur nicht öffnen, wird sie einmalig neu aufgebaut.
            Self.removeDefaultStore()
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, cloudKitDatabase: .none)]
            )
        }
        if resolved == nil {
            // In-Memory-Speicher: umgeht die Datenbankdatei vollständig,
            // damit die App auch bei einer beschädigten Datei startet.
            resolved = try? ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
            )
        }
        defaults.set(usedCloudKit, forKey: Self.usedCloudKitKey)
        container = resolved ?? (try! ModelContainer(
            for: Schema([OfficeDocument.self]),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        ))
        defaults.set("container", forKey: Self.lastStepKey)
    }

    static func timeStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date())
    }

    static func appendLog(_ entry: String) {
        var log = UserDefaults.standard.stringArray(forKey: "officeflow.launchLog") ?? []
        log.append("\(timeStamp()) · \(entry)")
        if log.count > 40 { log = Array(log.suffix(40)) }
        UserDefaults.standard.set(log, forKey: "officeflow.launchLog")
    }

    var body: some Scene {
        WindowGroup {
            if Self.diagnosticBuild {
                DiagnosticLaunchView()
            } else {
                Group {
                    if UserDefaults.standard.bool(forKey: Self.emergencyModeKey) {
                        EmergencyView()
                    } else {
                        ContentView()
                    }
                }
                .modelContainer(container!)
                .overlay {
                    if isLocked {
                        LockScreenView {
                            withAnimation(.snappy) { isLocked = false }
                        }
                        .transition(.opacity)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    // Verlassen in den Hintergrund sperrt die App wieder,
                    // sofern die Sperre aktiviert ist.
                    if phase == .background, AppLockManager.isEnabled {
                        isLocked = true
                    }
                }
            }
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
