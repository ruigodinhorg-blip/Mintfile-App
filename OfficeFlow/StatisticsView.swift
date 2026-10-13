//
//  StatisticsView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

struct StatisticsView: View {
    @Query(sort: \OfficeDocument.updatedAt, order: .reverse)
    private var allDocuments: [OfficeDocument]
    @Query(sort: \DocumentCategory.createdAt)
    private var customCategories: [DocumentCategory]

    /// Auswertung zählt nur Dokumente, die nicht im Papierkorb liegen.
    private var documents: [OfficeDocument] {
        allDocuments.filter { !$0.isDeleted }
    }

    private var allCategories: [DocCategory] {
        Category.allCases.map { DocCategory.builtIn($0) }
            + customCategories.map { DocCategory.custom($0) }
    }

    // Bericht exportieren: Das Teilen-Menü zeigt das erzeugte PDF.
    @State private var shareItem: ShareItem?

    private var inProgressCount: Int {
        documents.filter { $0.status == .inBearbeitung }.count
    }

    private var dueCount: Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        return documents.filter { doc in
            guard let due = doc.dueDate else { return false }
            return due >= today && doc.status != .archiviert && doc.status != .genehmigt
        }.count
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                statCards
                categoryCard
                statusCard
                monthCard
                durationCard
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    exportReport()
                } label: {
                    Label("Bericht exportieren", systemImage: "square.and.arrow.up")
                }
                .disabled(documents.isEmpty)

                Button {
                    printReport()
                } label: {
                    Label("Bericht drucken", systemImage: "printer")
                }
                .disabled(documents.isEmpty)
            }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
    }

    /// Erzeugt den PDF-Bericht (Kennzahlen pro Kategorie, Status und Monat)
    /// und öffnet das Teilen-Menü zum Versenden oder Speichern.
    private func exportReport() {
        if let url = StatisticsPDFComposer.makeReportPDF(for: documents) {
            shareItem = ShareItem(url: url)
        }
    }

    /// Erzeugt denselben PDF-Bericht und legt ihn direkt in den
    /// AirPrint-Druckdialog – ohne Umweg über das Teilen-Menü.
    private func printReport() {
        if let url = StatisticsPDFComposer.makeReportPDF(for: documents) {
            DocumentPrinter.present(url: url, jobName: "Mintfile-Auswertungsbericht")
        }
    }

    // MARK: - Kopf

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Auswertung")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.primary)
            Text("Deine Dokumente im Überblick")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }

    // MARK: - Kennzahlen

    private var statCards: some View {
        HStack(spacing: 10) {
            statCard(value: documents.count,
                     label: "Gesamtanzahl",
                     icon: "doc.fill",
                     color: .accentColor)
            statCard(value: inProgressCount,
                     label: "In Bearbeitung",
                     icon: "clock.fill",
                     color: .yellow)
            statCard(value: dueCount,
                     label: "Fällig",
                     icon: "calendar",
                     color: .red)
        }
    }

    private func statCard(value: Int, label: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(Circle().fill(color.opacity(0.15)))

            Text("\(value)")
                .font(.system(size: 26, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Nach Kategorie

    private var sortedCategoryCounts: [(category: DocCategory, count: Int)] {
        allCategories
            .map { c in (c, documents.filter { $0.category == c }.count) }
            .sorted { $0.1 > $1.1 }
    }

    private var categoryCard: some View {
        let entries = Array(sortedCategoryCounts.prefix(6))
        let maxCount = max(entries.first?.count ?? 1, 1)

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Nach Kategorie")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    CategoryManagementView()
                } label: {
                    HStack(spacing: 2) {
                        Text("Alle anzeigen")
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
                }
            }

            ForEach(entries, id: \.category) { entry in
                HStack(spacing: 12) {
                    Image(systemName: entry.category.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(entry.category.color))

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color(.tertiarySystemFill))
                            Capsule()
                                .fill(entry.category.color)
                                .frame(width: max(10, geo.size.width * CGFloat(entry.count) / CGFloat(maxCount)))
                        }
                    }
                    .frame(height: 10)

                    Text("\(entry.count)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .frame(minWidth: 24, alignment: .trailing)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Status-Verteilung

    private var statusSegments: [(status: DocStatus, count: Int)] {
        DocStatus.allCases.map { s in (s, documents.filter { $0.status == s }.count) }
    }

    private var statusCard: some View {
        let segments = statusSegments
        let total = segments.reduce(0) { $0 + $1.count }

        return VStack(alignment: .leading, spacing: 18) {
            Text("Status-Verteilung")
                .font(.headline)

            if total == 0 {
                HStack(spacing: 10) {
                    Image(systemName: "chart.pie")
                        .foregroundStyle(.tertiary)
                    Text("Noch keine Dokumente vorhanden.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 20) {
                    StatusDonutView(segments: segments, total: total)
                        .frame(width: 140, height: 140)

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(segments.filter { $0.count > 0 }, id: \.status) { segment in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(segment.status.color)
                                    .frame(width: 10, height: 10)
                                Text(segment.status.rawValue)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                Spacer(minLength: 8)
                                Text("\(segment.count) (\(Int((Double(segment.count) / Double(total) * 100).rounded())) %)")
                                    .font(.subheadline)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Dokumente pro Monat

    private var monthCard: some View {
        let cal = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "MMM"

        let months: [(label: String, count: Int)] = (0..<6).reversed().map { offset in
            let date = cal.date(byAdding: .month, value: -offset, to: Date()) ?? Date()
            let count = documents.filter {
                cal.isDate($0.createdAt, equalTo: date, toGranularity: .month)
            }.count
            return (formatter.string(from: date), count)
        }

        return VStack(alignment: .leading, spacing: 16) {
            Text("Dokumente pro Monat")
                .font(.headline)

            MonthBarChart(months: months)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - Bearbeitungsdauer

    private var durationCard: some View {
        let durations = documents.map { max(0, $0.updatedAt.timeIntervalSince($0.createdAt)) }
        let avgDays = durations.isEmpty ? 0 : (durations.reduce(0, +) / Double(durations.count)) / 86400
        let valueText = durations.isEmpty
            ? "–"
            : String(format: "%.1f", avgDays).replacingOccurrences(of: ".", with: ",") + " Tage"

        return VStack(alignment: .leading, spacing: 10) {
            Text("Bearbeitungsdauer")
                .font(.headline)

            HStack(spacing: 14) {
                Image(systemName: "timer")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.accentColor))

                VStack(alignment: .leading, spacing: 2) {
                    Text(valueText)
                        .font(.system(size: 24, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("Durchschnitt von Erstellung bis letzte Änderung")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }
}

// MARK: - Donut

private struct StatusDonutView: View {
    let segments: [(status: DocStatus, count: Int)]
    let total: Int

    var body: some View {
        Canvas { context, size in
            let active = segments.filter { $0.count > 0 }
            guard !active.isEmpty else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 15
            var start = Angle.degrees(-90)
            for segment in active {
                let fraction = Double(segment.count) / Double(max(total, 1))
                let end = start + Angle.degrees(360 * fraction)
                var path = Path()
                path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
                context.stroke(
                    path,
                    with: .color(segment.status.color),
                    style: StrokeStyle(lineWidth: 26, lineCap: .butt)
                )
                start = end
            }
        }
        .overlay {
            VStack(spacing: 0) {
                Text("\(total)")
                    .font(.system(size: 28, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                Text("Dokumente")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Balkendiagramm

private struct MonthBarChart: View {
    let months: [(label: String, count: Int)]

    var body: some View {
        let maxVal = max(months.map(\.count).max() ?? 1, 1)
        let niceMax = Int(ceil(Double(maxVal) / 4.0)) * 4

        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(months.indices, id: \.self) { index in
                VStack(spacing: 5) {
                    Text("\(months[index].count)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    ZStack(alignment: .bottom) {
                        VStack(spacing: 0) {
                            ForEach(0..<5, id: \.self) { line in
                                Rectangle()
                                    .fill(Color(.separator).opacity(0.25))
                                    .frame(height: 0.7)
                                if line < 4 {
                                    Spacer(minLength: 0)
                                }
                            }
                        }

                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.accentColor)
                            .frame(height: max(5, CGFloat(months[index].count) / CGFloat(niceMax) * 140))
                            .padding(.horizontal, 7)
                    }
                    .frame(height: 140)

                    Text(months[index].label)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}
