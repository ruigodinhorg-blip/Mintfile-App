//
//  DueCalendarView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

// MARK: - Fälligkeits-Kalender

/// Monatskalender, der alle Dokumente mit Fälligkeit auf ihre Tage verteilt:
/// markierte Tage mit Anzahl-Punkten (rot für überfällig, orange für
/// anstehend), antippbare Tagesliste der fälligen Dokumente und Blättern
/// zwischen den Monaten.
struct DueCalendarView: View {
    @Query(sort: \OfficeDocument.updatedAt, order: .reverse)
    private var allDocuments: [OfficeDocument]

    /// Aktuell angezeigter Monat (jeweils der 1. des Monats).
    @State private var displayedMonth: Date = Calendar.current.startOfMonth(for: Date())
    /// Ausgewählter Tag, dessen Fälligkeiten unten aufgelistet werden.
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: Date())

    private let calendar = Calendar.current

    /// Alle Dokumente mit Fälligkeit, die noch nicht erledigt sind.
    private var dueDocuments: [OfficeDocument] {
        allDocuments
            .filter { doc in
                doc.dueDate != nil && !doc.isDeleted
                    && doc.status != .archiviert && doc.status != .genehmigt
            }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    /// Fälligkeiten je Kalendertag, damit das Raster die Punkte zeichnen kann.
    private var dueByDay: [Date: [OfficeDocument]] {
        var map: [Date: [OfficeDocument]] = [:]
        for doc in dueDocuments {
            guard let due = doc.dueDate else { continue }
            map[calendar.startOfDay(for: due), default: []].append(doc)
        }
        return map
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                monthCard

                dayListCard

                Text("Tippe einen Tag an, um die Fälligkeiten zu sehen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("")
    }

    // MARK: Kopf

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Kalender")
                .font(.largeTitle.weight(.bold))
            Text("Deine Fälligkeiten im Monat")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    // MARK: Monatsraster

    private var monthCard: some View {
        VStack(spacing: 4) {
            HStack {
                Button {
                    withAnimation(.snappy) { moveMonth(-1) }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)

                Spacer()

                Text(monthTitle)
                    .font(.headline)

                Spacer()

                Button {
                    withAnimation(.snappy) { moveMonth(1) }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 10)

            // Wochentage Mo–So
            HStack(spacing: 0) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            // Tage des Monats inkl. grauer Randtage
            ForEach(0..<weekCount, id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { weekday in
                        let day = day(forWeek: week, weekday: weekday)
                        dayCell(day)
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: displayedMonth)
    }

    private var weekdaySymbols: [String] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "EEEEE"
        let all = (0..<7).map {
            formatter.string(from: calendar.date(byAdding: .day, value: $0, to: mondayReference)!)
        }
        return all
    }

    /// Beliebiger Montag als Referenz für die Reihenfolge Mo–So.
    private var mondayReference: Date {
        let start = calendar.startOfMonth(for: Date())
        return previousMonday(for: start)
    }

    private func moveMonth(_ delta: Int) {
        displayedMonth = calendar.date(byAdding: .month, value: delta, to: displayedMonth)
            ?? displayedMonth
    }

    /// Montag vor (oder an) dem gegebenen Tag.
    private func previousMonday(for date: Date) -> Date {
        var day = calendar.startOfDay(for: date)
        while calendar.component(.weekday, from: day) != 2 {
            day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        }
        return day
    }

    /// Anzahl der benötigten Wochen im angezeigten Monat.
    private var weekCount: Int {
        let offset = calendar.dateComponents([.day], from: firstGridDay, to: displayedMonth).day ?? 0
        let daysInMonth = calendar.range(of: .day, in: .month, for: displayedMonth)?.count ?? 30
        return (offset + daysInMonth + 6) / 7
    }

    /// Erster sichtbarer Tag im Raster (immer ein Montag).
    private var firstGridDay: Date {
        previousMonday(for: displayedMonth)
    }

    private func day(forWeek week: Int, weekday: Int) -> Date {
        calendar.date(byAdding: .day, value: week * 7 + weekday, to: firstGridDay)!
    }

    @ViewBuilder
    private func dayCell(_ day: Date) -> some View {
        let isInMonth = calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
        let isToday = calendar.isDateInToday(day)
        let isSelected = day == selectedDay
        let docs = dueByDay[day] ?? []
        let hasOverdue = docs.contains { doc in
            guard let due = doc.dueDate else { return false }
            return due < calendar.startOfDay(for: Date())
        }

        Button {
            withAnimation(.snappy) { selectedDay = day }
        } label: {
            VStack(spacing: 3) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.body.weight(isSelected || isToday ? .semibold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(
                        !isInMonth ? Color(.tertiaryLabel)
                        : (isToday || isSelected ? .white : .primary)
                    )
                    .frame(width: 32, height: 32)
                    .background {
                        if isToday || isSelected {
                            Circle().fill(isToday ? Color.accentColor : Color.accentColor.opacity(0.35))
                        }
                    }

                // Punkte je fälligem Dokument (max. 3)
                HStack(spacing: 2) {
                    ForEach(docs.prefix(3)) { doc in
                        Circle()
                            .fill(hasOverdueDot(doc) ? Color.red : Color.orange)
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Ein Punkt gilt als überfällig, wenn das Dokument vor heute fällig war.
    private func hasOverdueDot(_ doc: OfficeDocument) -> Bool {
        guard let due = doc.dueDate else { return false }
        return due < calendar.startOfDay(for: Date())
    }

    // MARK: Tagesliste

    private var dayListCard: some View {
        let docs = dueByDay[selectedDay] ?? []
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(listTitle)
                    .font(.title2.weight(.bold))
                Spacer()
                Text(selectedDay, style: .date)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 6)

            if docs.isEmpty {
                Text("Keine Fälligkeiten an diesem Tag.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 24)
            } else {
                ForEach(docs) { doc in
                    NavigationLink(value: doc) {
                        calendarRow(doc)
                    }
                    .buttonStyle(.plain)
                    if doc != docs.last {
                        Divider()
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    /// Titel der Tagesliste: "Heute" oder der Wochentag des gewählten Tags.
    private var listTitle: String {
        if calendar.isDateInToday(selectedDay) { return "Heute" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "EEEE, d. MMMM yyyy"
        return formatter.string(from: selectedDay)
    }

    private func calendarRow(_ doc: OfficeDocument) -> some View {
        HStack(spacing: 12) {
            Image(systemName: doc.category.icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(doc.category.color)
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(doc.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(doc.category.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(dueBadgeLabel(doc))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(badgeColor(doc).opacity(0.14)))
                    .foregroundStyle(badgeColor(doc))
            }

            Spacer(minLength: 8)

            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(90))
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    /// Badge-Text je Fälligkeit: überfällig, heute oder in n Tagen.
    private func dueBadgeLabel(_ doc: OfficeDocument) -> String {
        guard let due = doc.dueDate else { return "" }
        if due < calendar.startOfDay(for: Date()) {
            let days = calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: due),
                to: calendar.startOfDay(for: Date())
            ).day ?? 0
            return days == 1 ? "Seit gestern fällig" : "Seit \(days) Tagen fällig"
        }
        if calendar.isDateInToday(due) { return "Fällig heute" }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: Date()),
            to: calendar.startOfDay(for: due)
        ).day ?? 0
        return days == 1 ? "Fällig morgen" : "Fällig in \(days) Tagen"
    }

    /// Rot für Überfälliges, orange für Anstehendes.
    private func badgeColor(_ doc: OfficeDocument) -> Color {
        guard let due = doc.dueDate else { return .orange }
        return due < calendar.startOfDay(for: Date()) ? .red : .orange
    }
}

// MARK: - Helfer

private extension Calendar {
    /// Erster Tag des Monats des gegebenen Datums.
    func startOfMonth(for date: Date) -> Date {
        let components = dateComponents([.year, .month], from: date)
        return self.date(from: components) ?? date
    }
}