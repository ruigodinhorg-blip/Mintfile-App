//
//  MintfileWidget.swift
//  MintfileWidget
//
//  Startbildschirm-Widget: zeigt die Anzahl der fälligen Dokumente und die
//  nächsten Fälligkeiten – in der Optik der App (Mintgrün, helle Karten).
//

import WidgetKit
import SwiftUI

// MARK: - Datenschnappschuss (identisch zur App-Seite gespeichert)

struct WidgetDueItem: Codable {
    let title: String
    let dateText: String
    let dueInDays: Int
}

struct WidgetDueSnapshot: Codable {
    var dueCount: Int = 0
    var items: [WidgetDueItem] = []
    var savedAt: Date = Date()
}

enum WidgetSnapshotStore {
    static let appGroupID = "group.com.organizationName.OfficeFlow.shared"

    static var fileURL: URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupID
        )?.appendingPathComponent("due-widget.json")
    }

    static func load() -> WidgetDueSnapshot {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetDueSnapshot.self, from: data)
        else { return WidgetDueSnapshot() }
        return snapshot
    }
}

// MARK: - Timeline

struct MintfileWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetDueSnapshot
}

struct MintfileWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> MintfileWidgetEntry {
        MintfileWidgetEntry(date: Date(), snapshot: sampleSnapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (MintfileWidgetEntry) -> Void) {
        completion(MintfileWidgetEntry(date: Date(), snapshot: WidgetSnapshotStore.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MintfileWidgetEntry>) -> Void) {
        let entry = MintfileWidgetEntry(date: Date(), snapshot: WidgetSnapshotStore.load())
        // Regelmäßig auffrischen, damit Status (überfällig/nicht überfällig)
        // und Zahl mit dem Datenbestand aktuell bleiben.
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private var sampleSnapshot: WidgetDueSnapshot {
        WidgetDueSnapshot(
            dueCount: 3,
            items: [
                WidgetDueItem(title: "Rechnung IT-Dienstleister Q3", dateText: "18.10.2026", dueInDays: 0),
                WidgetDueItem(title: "Mietvertrag Büro", dateText: "20.10.2026", dueInDays: 2),
                WidgetDueItem(title: "Versicherungsnachweis", dateText: "03.11.2026", dueInDays: 16)
            ]
        )
    }
}

// MARK: - Darstellung

private let widgetMint = Color(red: 0.16, green: 0.76, blue: 0.55)

struct MintfileWidgetEntryView: View {
    var entry: MintfileWidgetProvider.Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                MediumDueView(snapshot: entry.snapshot)
            default:
                SmallDueView(snapshot: entry.snapshot)
            }
        }
        .containerBackground(for: .widget) {
            Color(.secondarySystemGroupedBackground)
        }
        .widgetURL(URL(string: "mintfile://due"))
    }
}

// Klein (2 × 2): Kopfzeile, große Zahl, nächste Fälligkeit.
private struct SmallDueView: View {
    let snapshot: WidgetDueSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(widgetMint))

                Text("Fälligkeiten")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Text("\(snapshot.dueCount)")
                .font(.system(size: 40, weight: .black, design: .rounded))
                .foregroundStyle(.primary)
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            Spacer(minLength: 0)

            if let next = snapshot.items.first {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(dotColor(next.dueInDays))
                            .frame(width: 7, height: 7)
                        Text(next.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text(next.dateText)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Nichts fällig")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// Mittel (4 × 2): Kopfzeile mit Zähler-Pill, Liste der nächsten Fälligkeiten.
private struct MediumDueView: View {
    let snapshot: WidgetDueSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(widgetMint))

                Text("Fälligkeiten")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(snapshot.dueCount) fällig")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(widgetMint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(widgetMint.opacity(0.14)))
            }

            if snapshot.items.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nichts fällig")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("Keine offenen Fälligkeiten")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(snapshot.items.prefix(3).enumerated()), id: \.offset) { index, item in
                        dueRow(item)
                        if index < min(snapshot.items.count, 3) - 1 {
                            Divider()
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func dueRow(_ item: WidgetDueItem) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(dotColor(item.dueInDays))
                .frame(width: 9, height: 9)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(item.dateText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
    }
}

/// Punkt-Farbe wie im Fälligkeiten-Bereich der App: rot = überfällig,
/// orange = demnächst, grau = später.
private func dotColor(_ dueInDays: Int) -> Color {
    if dueInDays < 0 { return .red }
    if dueInDays <= 7 { return .orange }
    return Color(.systemGray3)
}

// MARK: - Widget-Konfiguration

struct MintfileWidgetWidget: Widget {
    let kind: String = "com.organizationName.OfficeFlow.mintfilewidget.widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MintfileWidgetProvider()) { entry in
            MintfileWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Fälligkeiten")
        .description("Zeigt die Anzahl fälliger Dokumente und die nächste Fälligkeit.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct MintfileWidgetBundle: WidgetBundle {
    var body: some Widget {
        MintfileWidgetWidget()
    }
}