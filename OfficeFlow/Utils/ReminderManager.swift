//
//  ReminderManager.swift
//  OfficeFlow
//

import Foundation
import UserNotifications

/// Plant lokale Benachrichtigungen für fällige Dokumente:
/// einige Tage vor der Fälligkeit, am Fälligkeitstag und beim Überschreiten.
enum ReminderManager {

    static func baseID(for doc: OfficeDocument) -> String {
        "rem-\(doc.reminderID)"
    }

    private static func identifiers(for doc: OfficeDocument) -> [String] {
        let base = baseID(for: doc)
        return [base + "-pre", base + "-due", base + "-overdue"]
    }

    // MARK: - Berechtigung

    static func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    // MARK: - Planen / Entfernen

    /// Entfernt alle Benachrichtigungen eines Dokuments.
    static func cancel(for doc: OfficeDocument) async {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: identifiers(for: doc))
    }

    /// Plant die Benachrichtigungen eines Dokuments neu.
    static func schedule(for doc: OfficeDocument) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers(for: doc))

        guard doc.reminderEnabled,
              let due = doc.dueDate,
              doc.status != .archiviert,
              doc.status != .genehmigt else { return }

        let cal = Calendar.current
        let now = Date()
        let dueDay = cal.startOfDay(for: due)
        let base = baseID(for: doc)

        // 1. Drei Tage vor der Fälligkeit, um 9:00 Uhr
        if let preDay = cal.date(byAdding: .day, value: -3, to: dueDay),
           preDay > now,
           let triggerDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: preDay) {
            let content = UNMutableNotificationContent()
            content.title = "Erinnerung"
            content.body = "„\(doc.title)“ wird am \(formatted(due)) fällig."
            content.sound = .default
            add(content, id: base + "-pre", date: triggerDate)
        }

        // 2. Am Fälligkeitstag, um 9:00 Uhr
        if dueDay >= now,
           let triggerDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: dueDay),
           triggerDate > now {
            let content = UNMutableNotificationContent()
            content.title = "Heute fällig"
            content.body = "„\(doc.title)“ ist heute fällig."
            content.sound = .default
            add(content, id: base + "-due", date: triggerDate)
        }

        // 3. Beim Überschreiten: Erinnerung am nächsten Morgen, um 9:00 Uhr
        if dueDay < now,
           let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)),
           let triggerDate = cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) {
            let content = UNMutableNotificationContent()
            content.title = "Überfällig"
            content.body = "„\(doc.title)“ ist überfällig – bitte erledigen."
            content.sound = .default
            add(content, id: base + "-overdue", date: triggerDate)
        }
    }

    /// Gleicht geplante Benachrichtigungen mit dem Datenbestand ab:
    /// entfernt Verwaiste (z. B. gelöschte oder erledigte Dokumente)
    /// und plant aktive Erinnerungen neu.
    static func syncAll(_ docs: [OfficeDocument]) async {
        let center = UNUserNotificationCenter.current()
        let activeDocs = docs.filter {
            $0.reminderEnabled && $0.dueDate != nil
                && $0.status != .archiviert && $0.status != .genehmigt
        }
        let activeBases = Set(activeDocs.map { baseID(for: $0) })

        let pending = await center.pendingNotificationRequests()
        let stale = pending
            .map(\.identifier)
            .filter { id in
                guard id.hasPrefix("rem-") else { return false }
                return !activeBases.contains(base(ofIdentifier: id))
            }
        if !stale.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: stale)
        }

        for doc in activeDocs {
            await schedule(for: doc)
        }
    }

    // MARK: - Private Helfer

    private static func base(ofIdentifier id: String) -> String {
        if id.hasSuffix("-overdue") { return String(id.dropLast(8)) }
        if id.hasSuffix("-pre") || id.hasSuffix("-due") { return String(id.dropLast(4)) }
        return id
    }

    private static func add(_ content: UNMutableNotificationContent, id: String, date: Date) {
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: date
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private static func formatted(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "d. MMMM yyyy"
        return formatter.string(from: date)
    }
}
