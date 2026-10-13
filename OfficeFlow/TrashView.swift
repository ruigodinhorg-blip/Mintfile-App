//
//  TrashView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

/// Papierkorb: gelöschte Dokumente bleiben hier 30 Tage lang ansehbar und
/// lassen sich mit einem Tipp wiederherstellen oder endgültig löschen.
/// Nach Ablauf der Frist entfernt die App die Einträge automatisch.
struct TrashView: View {
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \OfficeDocument.deletedAt, order: .reverse)
    private var trashed: [OfficeDocument]

    @State private var docToDeletePermanently: OfficeDocument?
    @State private var showingEmptyConfirm = false

    var body: some View {
        Group {
            if trashed.isEmpty {
                emptyState
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        infoCard

                        VStack(spacing: 0) {
                            ForEach(trashed) { doc in
                                row(doc)
                                if doc != trashed.last {
                                    Divider().padding(.leading, 54)
                                }
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.secondarySystemGroupedBackground))
                        )
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Papierkorb")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    showingEmptyConfirm = true
                } label: {
                    Label("Papierkorb leeren", systemImage: "trash")
                }
                .disabled(trashed.isEmpty)
            }
        }
        .confirmationDialog(
            "Papierkorb leeren?",
            isPresented: $showingEmptyConfirm,
            titleVisibility: .visible
        ) {
            Button("Endgültig löschen", role: .destructive) { emptyTrash() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Alle \(trashed.count) Dokumente werden endgültig entfernt – auch ihre Anhänge.")
        }
        .confirmationDialog(
            "Endgültig löschen?",
            isPresented: Binding(
                get: { docToDeletePermanently != nil },
                set: { if !$0 { docToDeletePermanently = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Endgültig löschen", role: .destructive) {
                if let doc = docToDeletePermanently {
                    withAnimation(.snappy) {
                        TrashBin.deletePermanently(doc, in: modelContext)
                    }
                }
                docToDeletePermanently = nil
            }
            Button("Abbrechen", role: .cancel) { docToDeletePermanently = nil }
        } message: {
            Text("„\(docToDeletePermanently?.title ?? "")“ wird samt Anhängen endgültig entfernt. Das kann nicht rückgängig gemacht werden.")
        }
        .onAppear {
            // Abgelaufene Einträge (älter als 30 Tage) entfernen.
            TrashBin.purgeExpired(in: modelContext)
        }
    }

    // MARK: - Info

    private var infoCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "trash.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            Text("Gelöschte Dokumente bleiben 30 Tage im Papierkorb und werden danach automatisch endgültig entfernt.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.orange.opacity(0.10))
        )
    }

    // MARK: - Zeilen

    private func row(_ doc: OfficeDocument) -> some View {
        NavigationLink(value: doc) {
            HStack(spacing: 12) {
                Image(systemName: doc.category.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(doc.category.color)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(doc.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(doc.category.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Buttons: Wiederherstellen und endgültig löschen.
                Button {
                    withAnimation(.snappy) { TrashBin.restore(doc, in: modelContext) }
                } label: {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    docToDeletePermanently = doc
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.red)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                withAnimation(.snappy) { TrashBin.restore(doc, in: modelContext) }
            } label: {
                Label("Wiederherstellen", systemImage: "arrow.uturn.backward.circle")
            }
            Button(role: .destructive) {
                docToDeletePermanently = doc
            } label: {
                Label("Endgültig löschen", systemImage: "trash")
            }
        }
    }

    // MARK: - Aktionen

    private func emptyTrash() {
        withAnimation(.snappy) {
            for doc in trashed {
                TrashBin.deletePermanently(doc, in: modelContext)
            }
        }
    }

    // MARK: - Leer

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "trash")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Der Papierkorb ist leer")
                .font(.headline)
            Text("Gelöschte Dokumente landen für 30 Tage hier,\nbevor sie endgültig entfernt werden.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 60)
        .frame(maxWidth: .infinity)
    }
}