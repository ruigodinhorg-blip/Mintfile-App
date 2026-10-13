//
//  WeeklyDueSummary.swift
//  OfficeFlow
//
//  Wöchentliche Fälligkeits-Zusammenfassung: eine lokale Benachrichtigung
//  jeden Montagmorgen, die die Anzahl der in dieser Woche fälligen
//  Dokumente zusammenfasst.
//

import Foundation
import UserNotifications

enum WeeklyDueSummaryManager {

    static let enabledKey = "officeflow.weeklyDueSummaryEnabled"
    private static let notificationID = "weekly-due-summary"

    /// Ist die wöchentliche Zusammenfassung aktiviert?
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
    }

    static func setEnabled(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: enabledKey)
        if !enabled {
            UNUserNotificationCenter.current()
                .removePendingNotificationRequests(withIdentifiers: [notificationID])
        }
    }

    // MARK: - Planen / Aktualisieren

    /// Berechnet die Fälligkeiten der aktuellen Woche und plant (oder
    /// entfernt) die wiederkehrende Montags-Benachrichtigung entsprechend.
    /// Wird beim Öffnen der App und beim Wechsel in den Hintergrund
    /// aufgerufen, damit die Zahl immer aktuell ist.
    static func refresh(documents: [OfficeDocument]) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])

        guard isEnabled else { return }
        guard await ReminderManager.requestAuthorization() else { return }

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        // Fällige, noch nicht erledigte Dokumente mit Fälligkeit in der
        // aktuellen Kalenderwoche (Montag bis Sonntag).
        let weekStart = today
        let weekEnd = cal.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        let dueThisWeek = documents
            .filter { !$0.isDeleted }
            .compactMap { doc -> Date? in
                guard let due = doc.dueDate,
                      doc.status != .archiviert,
                      doc.status != .genehmigt,
                      due >= weekStart, due < weekEnd else { return nil }
                return due
            }
            .sorted()

        guard !dueThisWeek.isEmpty else { return }

        let count = dueThisWeek.count
        var body = count == 1
            ? "1 Fälligkeit diese Woche"
            : "\(count) Fälligkeiten diese Woche"

        // Die nächste anstehende Fälligkeit benennen (z. B. "am Mittwoch").
        if let next = dueThisWeek.first(where: { $0 >= today }) ?? dueThisWeek.first {
            body += " – die nächste \(dayPhrase(for: next, today: today))."
        }

        let content = UNMutableNotificationContent()
        content.title = "Wochenübersicht"
        content.body = body
        content.sound = .default

        // Wiederkehrend jeden Montagmorgen um 9:00 Uhr.
        var components = DateComponents()
        components.weekday = 2 // Montag
        components.hour = 9
        components.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: notificationID,
                                            content: content,
                                            trigger: trigger)
        _ = try? await center.add(request)
    }

    // MARK: - Private Helfer

    /// Menschlicher Ausdruck für den Fälligkeitstag:
    /// "heute", "morgen" oder "am Wochentag".
    private static func dayPhrase(for date: Date, today: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "heute" }
        if cal.isDateInTomorrow(date) { return "morgen" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "EEEE"
        let day = formatter.string(from: date)
        return "am \(day)"
    }
}