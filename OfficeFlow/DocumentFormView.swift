//
//  DocumentFormView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

struct DocumentFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let document: OfficeDocument?

    @Query(sort: \DocumentCategory.createdAt) private var customCategories: [DocumentCategory]

    @State private var title = ""
    @State private var content = ""
    @State private var category: DocCategory = .builtIn(.sonstiges)
    @State private var status: DocStatus = .neu
    @State private var hasDueDate = false
    @State private var dueDate = Date().addingTimeInterval(7 * 86400)
    @State private var tagsText = ""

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
                Section("Allgemein") {
                    TextField("Titel", text: $title)

                    Picker("Kategorie", selection: $category) {
                        ForEach(allCategories, id: \.self) { c in
                            Label(c.name, systemImage: c.icon).tag(c)
                        }
                    }

                    Picker("Status", selection: $status) {
                        ForEach(DocStatus.allCases) { s in
                            Label(s.rawValue, systemImage: s.icon).tag(s)
                        }
                    }
                }

                Section("Fälligkeit") {
                    Toggle("Dokument hat Fälligkeit", isOn: $hasDueDate.animation())
                    if hasDueDate {
                        DatePicker("Fällig am", selection: $dueDate, displayedComponents: .date)
                    }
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

                Section {
                    TextField("z. B. miete, q1, kunde-a", text: $tagsText)
                        .autocorrectionDisabled()
                } header: {
                    Text("Schlagwörter")
                } footer: {
                    Text("Mehrere Schlagwörter mit Komma trennen.")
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
        }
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
            doc.updatedAt = Date()
        } else {
            let newDoc = OfficeDocument(
                title: title.trimmingCharacters(in: .whitespaces),
                documentContent: content,
                categoryRaw: Category.sonstiges.rawValue,
                statusRaw: status.rawValue,
                tags: tags,
                dueDate: hasDueDate ? dueDate : nil,
                createdAt: Date(),
                updatedAt: Date()
            )
            switch category {
            case .builtIn(let c):
                newDoc.categoryRaw = c.rawValue
            case .custom(let c):
                newDoc.categoryRef = c
            }
            modelContext.insert(newDoc)
        }
        try? modelContext.save()
        dismiss()
    }
}
