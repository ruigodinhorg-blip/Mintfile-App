//
//  DocumentFormView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import UIKit

struct DocumentFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let document: OfficeDocument?

    @Query(sort: \DocumentCategory.createdAt) private var customCategories: [DocumentCategory]
    @Query(sort: \DocumentTemplate.title) private var templates: [DocumentTemplate]

    @State private var title = ""
    @State private var content = ""
    @State private var category: DocCategory = .builtIn(.sonstiges)
    @State private var status: DocStatus = .neu
    @State private var hasDueDate = false
    @State private var dueDate = Date().addingTimeInterval(7 * 86400)
    // Wiederkehrende Fälligkeit: wöchentlich, monatlich oder jährlich.
    @State private var recurrence: RecurrenceRule? = nil
    @State private var tagsText = ""
    @State private var pendingScans: [UIImage] = []
    @State private var showingScanner = false
    // Schlagwort-Vorschläge aus dem per Texterkennung erkannten
    // Text der Scans (gespeicherte Anhänge und frisch gescannte Seiten).
    @State private var pendingScanTexts: [String] = []
    @State private var suggestions: [String] = []
    // Eigene Kategorie direkt im Formular anlegen, ohne es zu verlassen.
    @State private var showingNewCategory = false
    @State private var categoryCountBefore = 0

    private var allCategories: [DocCategory] {
        Category.allCases.map { DocCategory.builtIn($0) }
            + customCategories.map { DocCategory.custom($0) }
    }

    init(document: OfficeDocument? = nil) {
        self.document = document
    }

    var body: some View {
        NavigationStack {
            Form {
                if document == nil && !templates.isEmpty {
                    Section {
                        Menu {
                            ForEach(templates) { template in
                                Button {
                                    apply(template)
                                } label: {
                                    Label(template.title, systemImage: template.category.icon)
                                }
                            }
                        } label: {
                            Label("Vorlage übernehmen", systemImage: "square.on.square")
                                .foregroundStyle(.tint)
                        }
                    } header: {
                        Text("Vorlage")
                    } footer: {
                        Text("Füllt Titel, Kategorie, Inhalt und Schlagwörter der gewählten Vorlage vor.")
                    }
                }

                Section("Allgemein") {
                    TextField("Titel", text: $title)

                    Picker("Kategorie", selection: $category) {
                        ForEach(allCategories, id: \.self) { c in
                            Label(c.name, systemImage: c.icon).tag(c)
                        }
                        Divider()
                        Button {
                            categoryCountBefore = customCategories.count
                            showingNewCategory = true
                        } label: {
                            Label("Neue Kategorie …", systemImage: "plus.circle")
                                .foregroundStyle(.tint)
                        }
                    }
                    .pickerStyle(.menu)

                    Picker("Status", selection: $status) {
                        ForEach(DocStatus.allCases) { s in
                            Label(s.rawValue, systemImage: s.icon).tag(s)
                        }
                    }
                }

                Section {
                    Toggle("Dokument hat Fälligkeit", isOn: $hasDueDate.animation())
                    if hasDueDate {
                        DatePicker("Fällig am", selection: $dueDate, displayedComponents: .date)

                        Picker("Wiederholt", selection: $recurrence) {
                            Text("Keine").tag(RecurrenceRule?.none)
                            ForEach(RecurrenceRule.allCases) { rule in
                                Text(rule.rawValue).tag(RecurrenceRule?.some(rule))
                            }
                        }
                    }
                } header: {
                    Text("Fälligkeit")
                } footer: {
                    Text(hasDueDate
                         ? "Wiederholung gesetzt: Wird das Dokument auf Genehmigt oder Archiviert gestellt, legt die App das nächste Dokument automatisch mit verschobener Fälligkeit an."
                         : "Zeigt in der Fälligkeiten-Übersicht an, wann etwas zu erledigen ist.")
                }

                Section("Inhalt") {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $content)
                            .frame(minHeight: 160)
                        if content.isEmpty {
                            Text("Inhalt oder Notizen zum Dokument …")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
                }

                Section("Anhänge scannen") {
                    if DocumentScannerSheet.isSupported {
                        Button {
                            showingScanner = true
                        } label: {
                            Label("Seiten scannen", systemImage: "doc.viewfinder")
                                .foregroundStyle(.tint)
                        }
                    } else {
                        Label("Scannen wird auf diesem Gerät nicht unterstützt", systemImage: "doc")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if !pendingScans.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(pendingScans.count) gescannte \(pendingScans.count == 1 ? "Seite" : "Seiten") – werden mit dem Sichern angehängt")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            PendingScansGrid(images: pendingScans) { index in
                                pendingScans.remove(at: index)
                            }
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
                    Text("Mehrere Schlagwörter mit Komma trennen. Vorschläge aus dem erkannten Text der Scans per Tipp übernehmen.")
                }
            }
            .navigationTitle(document == nil ? "Neues Dokument" : "Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sichern") { save() }
                        .font(.body.weight(.semibold))
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: loadExisting)
            .sheet(isPresented: $showingNewCategory) {
                CategoryEditorView()
                    .onDisappear {
                        // Nach dem Anlegen wird die neue Kategorie sofort
                        // ausgewählt (neueste = zuletzt gesichert).
                        if customCategories.count > categoryCountBefore,
                           let latest = customCategories.last {
                            category = .custom(latest)
                        }
                    }
            }
            .sheet(isPresented: $showingScanner) {
                DocumentScannerSheet { pages in
                    pendingScans.append(contentsOf: pages)
                    recognizePendingScans(pages)
                }
            }
        }
    }

    private func apply(_ template: DocumentTemplate) {
        title = template.title
        content = template.templateContent
        category = template.category
        tagsText = template.tags.joined(separator: ", ")
    }

    private func loadExisting() {
        guard let doc = document, title.isEmpty else { return }
        title = doc.title
        content = doc.documentContent
        category = doc.category
        status = doc.status
        tagsText = doc.tags.joined(separator: ", ")
        if let due = doc.dueDate {
            hasDueDate = true
            dueDate = due
        }
        recurrence = doc.recurrence
        refreshSuggestions()
    }

    // MARK: - Schlagwort-Vorschläge aus Scans

    /// Berechnet die Vorschläge neu aus dem erkannten Text der
    /// gespeicherten Anhänge und der frisch gescannten Seiten.
    private func refreshSuggestions() {
        var texts = pendingScanTexts
        if let doc = document {
            texts += doc.attachmentList.map(\.ocrText)
        }
        suggestions = TagSuggestionEngine.suggestions(
            ocrTexts: texts,
            existingTags: currentTags()
        )
    }

    private func currentTags() -> [String] {
        tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Übernimmt einen vorgeschlagenen Schlagwort-Chip ins Formular.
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

    /// Läuft die Texterkennung auf den frisch gescannten Seiten, sobald
    /// sie im Formular ankommen, und leitet daraus Vorschläge ab.
    private func recognizePendingScans(_ pages: [UIImage]) {
        Task { @MainActor in
            for page in pages {
                guard let data = page.jpegData(compressionQuality: 0.9) else { continue }
                let text = await TextRecognition.recognizeText(in: data)
                guard !text.isEmpty else { continue }
                pendingScanTexts.append(text)
                refreshSuggestions()
            }
        }
    }

    private func save() {
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        if let doc = document {
            doc.title = title.trimmingCharacters(in: .whitespaces)
            doc.documentContent = content
            switch category {
            case .builtIn(let c):
                doc.categoryRaw = c.rawValue
                doc.categoryRef = nil
            case .custom(let c):
                doc.categoryRaw = Category.sonstiges.rawValue
                doc.categoryRef = c
            }
            doc.statusRaw = status.rawValue
            doc.tags = tags
            doc.dueDate = hasDueDate ? dueDate : nil
            doc.recurrence = hasDueDate ? recurrence : nil
            doc.updatedAt = Date()
        }

        let newDoc: OfficeDocument?
        if document != nil {
            newDoc = nil
        } else {
            let created = OfficeDocument(
                title: title.trimmingCharacters(in: .whitespaces),
                documentContent: content,
                categoryRaw: Category.sonstiges.rawValue,
                statusRaw: status.rawValue,
                tags: tags,
                dueDate: hasDueDate ? dueDate : nil,
                createdAt: Date(),
                updatedAt: Date()
            )
            created.recurrence = hasDueDate ? recurrence : nil
            switch category {
            case .builtIn(let c):
                created.categoryRaw = c.rawValue
            case .custom(let c):
                created.categoryRef = c
            }
            modelContext.insert(created)
            // Automatisches Aktenzeichen beim Anlegen vergeben.
            created.fileNumber = DocumentNumbering.nextNumber(in: modelContext)
            newDoc = created
        }

        // Gescannte Seiten als Anhänge sichern – die Texterkennung läuft
        // automatisch, sobald der Anhang gespeichert ist.
        let target = document ?? newDoc
        for page in pendingScans {
            let raw = page.jpegData(compressionQuality: 0.9) ?? Data()
            let data = AttachmentStore.processedData(from: raw, maxDimension: 2000)
            AttachmentStore.storeAttachment(data, for: target, in: modelContext)
        }
        pendingScans = []
        try? modelContext.save()
        dismiss()
    }
}
