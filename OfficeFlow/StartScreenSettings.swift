//
//  StartScreenSettings.swift
//  OfficeFlow
//
//  Startbildschirm-Reihenfolge anpassen: Die Sektionen Favoriten,
//  Schnell-Scan, Fälligkeiten und Filterleiste lassen sich abschalten
//  und neu anordnen. Die Einstellung bleibt dauerhaft lokal gespeichert.
//

import SwiftUI

/// Die abschaltbaren Sektionen des Startbildschirms.
enum StartScreenSection: String, CaseIterable, Identifiable {
    case favorites = "Favoriten"
    case quickScan = "Schnell-Scan"
    case due = "Fälligkeiten"
    case filters = "Filterleiste"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .favorites: "star.fill"
        case .quickScan: "doc.viewfinder.fill"
        case .due: "calendar.badge.exclamationmark"
        case .filters: "line.3.horizontal.decrease.circle"
        }
    }
}

/// Speichert Reihenfolge und Abschaltung der Startbildschirm-Sektionen
/// dauerhaft lokal (bleibt über App-Neustarts erhalten).
enum StartScreenLayout {
    private static let orderKey = "officeflow.startScreen.order"
    private static let disabledKey = "officeflow.startScreen.disabled"

    /// Gespeicherte Reihenfolge; fehlende Sektionen werden in der
    /// Standard-Reihenfolge angehängt, damit nichts verloren geht.
    static var order: [StartScreenSection] {
        let stored = (UserDefaults.standard.stringArray(forKey: orderKey) ?? [])
            .compactMap { StartScreenSection(rawValue: $0) }
        var result = stored
        for section in StartScreenSection.allCases where !result.contains(section) {
            result.append(section)
        }
        return result
    }

    static func save(order: [StartScreenSection]) {
        UserDefaults.standard.set(order.map(\.rawValue), forKey: orderKey)
    }

    static var disabledSections: Set<StartScreenSection> {
        let stored = (UserDefaults.standard.stringArray(forKey: disabledKey) ?? [])
            .compactMap { StartScreenSection(rawValue: $0) }
        return Set(stored)
    }

    static func save(disabled: Set<StartScreenSection>) {
        UserDefaults.standard.set(disabled.map(\.rawValue).sorted(), forKey: disabledKey)
    }

    /// Ob eine Sektion gerade auf dem Startbildschirm erscheint.
    static func isActive(_ section: StartScreenSection) -> Bool {
        !disabledSections.contains(section)
    }
}

/// Einstellungs-Bildschirm: Sektionen an-/abschalten und neu anordnen.
struct StartScreenSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var order: [StartScreenSection] = StartScreenLayout.order
    @State private var disabled: Set<StartScreenSection> = StartScreenLayout.disabledSections

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(order.enumerated()), id: \.element) { index, section in
                        sectionRow(index: index, section: section)
                    }
                } header: {
                    Text("Sektionen")
                } footer: {
                    Text("Abschalten, was du nicht brauchst, und die Reihenfolge mit den Pfeil-Tasten anpassen. Der Startbildschirm baut sich dann genau so auf. Abgeschaltete Sektionen kehren beim Wieder-Einschalten an ihren Platz zurück.")
                }

                Section {
                    Button {
                        withAnimation(.snappy) {
                            order = StartScreenSection.allCases.map { $0 }
                            disabled = []
                            StartScreenLayout.save(order: order)
                            StartScreenLayout.save(disabled: disabled)
                        }
                    } label: {
                        Label("Standard-Reihenfolge wiederherstellen", systemImage: "arrow.counterclockwise")
                            .foregroundStyle(.tint)
                    }
                }
            }
            .navigationTitle("Startbildschirm anpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }

    private func sectionRow(index: Int, section: StartScreenSection) -> some View {
        HStack(spacing: 12) {
            Image(systemName: section.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32)

            Toggle(isOn: Binding(
                get: { !disabled.contains(section) },
                set: { enabled in
                    withAnimation(.snappy) {
                        if enabled {
                            disabled.remove(section)
                        } else {
                            disabled.insert(section)
                        }
                        StartScreenLayout.save(disabled: disabled)
                    }
                }
            )) {
                Text(section.rawValue)
                    .font(.subheadline.weight(.medium))
            }

            VStack(spacing: 2) {
                Button {
                    move(section, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(index == 0 ? Color(.tertiaryLabel) : Color.accentColor)
                        .frame(width: 30, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(index == 0)

                Button {
                    move(section, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(index == order.count - 1 ? Color(.tertiaryLabel) : Color.accentColor)
                        .frame(width: 30, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(index == order.count - 1)
            }
        }
        .padding(.vertical, 2)
    }

    private func move(_ section: StartScreenSection, by: Int) {
        guard let index = order.firstIndex(of: section) else { return }
        let newIndex = index + by
        guard order.indices.contains(newIndex) else { return }
        withAnimation(.snappy) {
            order.remove(at: index)
            order.insert(section, at: newIndex)
            StartScreenLayout.save(order: order)
        }
    }
}