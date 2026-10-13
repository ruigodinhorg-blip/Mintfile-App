//
//  QuickScanView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import UIKit

/// Minimales Formular nach dem Schnell-Scan: nur Titel (mit heutigem Datum
/// vorbelegt), Kategorie und Schlagwörter. Das Dokument wird direkt mit den
/// gescannten Seiten gespeichert – ohne Umwege über das volle Anlege-Formular.
struct QuickScanView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \DocumentCategory.createdAt) private var customCategories: [DocumentCategory]

    @State var pages: [UIImage]
    @State private var title = ""
    @State private var category: DocCategory = .builtIn(.sonstiges)
    @State private var tagsText = ""
    @State private var suggestions: [String] = []
    @State private var ocrTexts: [String] = []
    @State private var hasPrepared = false

    private var allCategories: [DocCategory] {
        Category.allCases.map { DocCategory.builtIn($0) }
            + customCategories.map { DocCategory.custom($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Scans") {
                    if pages.isEmpty {
                        Label("Keine gescannten Seiten", systemImage: "doc")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(pages.count) \(pages.count == 1 ? "Seite" : "Seiten") gescannt – werden beim Sichern angehängt")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        PendingScansGrid(images: pages) { index in
                            pages.remove(at: index)
                        }
                    }
                }

                Section("Allgemein") {
                    TextField("Titel", text: $title)
                    Picker("Kategorie", selection: $category) {
                        ForEach(allCategories, id: \.self) { c in
                            Label(c.name, systemImage: c.icon).tag(c)
                        }
                    }
                }

                Section {
                    TextField("z. B. miete, q1, kunde-a", text: $tagsText)
                        .autocorrectionDisabled()

                    if !suggestions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Vorschläge aus Scans", systemImage: "sparkles")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            FlowLayout(spacing: 8) {
                                ForEach(suggestions, id: \.self) { tag in
                                    Button {
                                        applySuggestion(tag)
                                    } label: {
                                        Label(tag, systemImage: "plus")
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Capsule().fill(Color.mint.opacity(0.15)))
                                            .foregroundStyle(.mint)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                } header: {
                    Text("Schlagwörter")
                } footer: {
                    Text("Vorschläge stammen aus dem erkannten Text der Scans.")
                }
            }
            .navigationTitle("Schnell-Scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sichern") { save() }
                        .font(.body.weight(.semibold))
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || pages.isEmpty)
                }
            }
            .onAppear {
                Task { await prepare() }
            }
        }
    }

    private func prepare() async {
        guard !hasPrepared else { return }
        hasPrepared = true

        // Titel mit heutigem Datum vorbelegen.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "d. MMMM yyyy"
        title = "Scan \(formatter.string(from: Date()))"

        // Texterkennung für Schlagwort-Vorschläge starten.
        for page in pages {
            guard let data = page.jpegData(compressionQuality: 0.9) else { continue }
            let text = await TextRecognition.recognizeText(in: data)
            guard !text.isEmpty else { continue }
            ocrTexts.append(text)
            refreshSuggestions()
        }
    }

    private func refreshSuggestions() {
        suggestions = TagSuggestionEngine.suggestions(
            ocrTexts: ocrTexts,
            existingTags: currentTags()
        )
    }

    private func currentTags() -> [String] {
        tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private func applySuggestion(_ tag: String) {
        var tags = currentTags()
        if !tags.contains(where: { $0.lowercased() == tag.lowercased() }) {
            tags.append(tag)
            tagsText = tags.joined(separator: ", ")
        }
        withAnimation(.snappy) {
            suggestions.removeAll { $0 == tag }
        }
    }

    private func save() {
        let created = OfficeDocument(
            title: title.trimmingCharacters(in: .whitespaces),
            documentContent: "",
            categoryRaw: Category.sonstiges.rawValue,
            statusRaw: DocStatus.neu.rawValue,
            tags: currentTags(),
            dueDate: nil,
            createdAt: Date(),
            updatedAt: Date()
        )

        switch category {
        case .builtIn(let c):
            created.categoryRaw = c.rawValue
        case .custom(let c):
            created.categoryRef = c
        }

        modelContext.insert(created)
        // Automatisches Aktenzeichen beim Anlegen vergeben.
        created.fileNumber = DocumentNumbering.nextNumber(in: modelContext)

        // Gescannte Seiten als Anhänge sichern – die Texterkennung läuft
        // automatisch, sobald der Anhang gespeichert ist.
        for page in pages {
            let raw = page.jpegData(compressionQuality: 0.9) ?? Data()
            let data = AttachmentStore.processedData(from: raw, maxDimension: 2000)
            AttachmentStore.storeAttachment(data, for: created, in: modelContext)
        }

        try? modelContext.save()
        dismiss()
    }
}

#Preview {
    QuickScanView(pages: [])
        .modelContainer(for: OfficeDocument.self, inMemory: true)
}