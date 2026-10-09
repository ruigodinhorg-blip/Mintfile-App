//
//  TemplatesView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

/// Bildschirm „Vorlagen": Anlegen, Bearbeiten und Löschen von
/// wiederverwendbaren Dokumentvorlagen.
struct TemplatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DocumentTemplate.updatedAt, order: .reverse)
    private var templates: [DocumentTemplate]

    @State private var searchText = ""
    @State private var editingTemplate: DocumentTemplate?
    @State private var showingNewTemplate = false
    @State private var templateToDelete: DocumentTemplate?
    @State private var showingDeleteConfirmation = false

    private var filteredTemplates: [DocumentTemplate] {
        guard !searchText.isEmpty else { return templates }
        return templates.filter { template in
            template.title.localizedCaseInsensitiveContains(searchText)
            || template.templateContent.localizedCaseInsensitiveContains(searchText)
            || template.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if templates.isEmpty {
                    emptyState
                } else if filteredTemplates.isEmpty {
                    noMatches
                } else {
                    templateCard
                }

                createButton
            }
            .padding(.horizontal)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Vorlagen")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, prompt: "Vorlage suchen")
        .sheet(isPresented: $showingNewTemplate) {
            TemplateFormView(template: nil)
        }
        .sheet(item: $editingTemplate) { template in
            TemplateFormView(template: template)
        }
        .confirmationDialog(
            templateToDelete.map { "„\($0.title)“ löschen?" } ?? "",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Vorlage löschen", role: .destructive) {
                if let template = templateToDelete {
                    delete(template)
                }
            }
            Button("Abbrechen", role: .cancel) { }
        }
    }

    // MARK: - Liste

    private var templateCard: some View {
        VStack(spacing: 0) {
            ForEach(filteredTemplates) { template in
                templateRow(template)
                if template != filteredTemplates.last {
                    Divider()
                        .padding(.leading, 72)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func templateRow(_ template: DocumentTemplate) -> some View {
        Button {
            editingTemplate = template
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(template.category.color)
                    Image(systemName: template.category.icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 6) {
                    Text(template.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        chip(template.category.name)

                        if !template.tags.isEmpty {
                            chip(template.tags.count == 1
                                 ? "1 Tag"
                                 : "\(template.tags.count) Tags")
                        }
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editingTemplate = template
            } label: {
                Label("Bearbeiten", systemImage: "pencil")
            }
            Button(role: .destructive) {
                templateToDelete = template
                showingDeleteConfirmation = true
            } label: {
                Label("Löschen", systemImage: "trash")
            }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color(.tertiarySystemFill)))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    // MARK: - Leere Zustände

    private var emptyState: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(.secondarySystemGroupedBackground))
                Image(systemName: "doc.fill")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 96, height: 96)

            Text("Noch keine Vorlagen")
                .font(.headline)

            Text("Lege wiederverwendbare Vorlagen an,\num Zeit zu sparen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }

    private var noMatches: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text("Keine Treffer")
                .font(.headline)
            Text("Passe die Suche an.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Aktionen

    private var createButton: some View {
        Button {
            showingNewTemplate = true
        } label: {
            Label("Vorlage anlegen", systemImage: "plus")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private func delete(_ template: DocumentTemplate) {
        modelContext.delete(template)
        try? modelContext.save()
    }
}

// MARK: - Vorlagen-Editor

/// Formular zum Anlegen und Bearbeiten einer Vorlage:
/// Titel, Kategorie, Schlagwörter und Standardinhalt.
struct TemplateFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let template: DocumentTemplate?

    @Query(sort: \DocumentCategory.createdAt) private var customCategories: [DocumentCategory]

    @State private var title = ""
    @State private var content = ""
    @State private var category: DocCategory = .builtIn(.sonstiges)
    @State private var tagsText = ""
    @State private var didLoad = false

    private var allCategories: [DocCategory] {
        Category.allCases.map { DocCategory.builtIn($0) }
            + customCategories.map { DocCategory.custom($0) }
    }

    init(template: DocumentTemplate?) {
        self.template = template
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
                }

                Section {
                    TextField("z. B. miete, q1, kunde-a", text: $tagsText)
                        .autocorrectionDisabled()
                } header: {
                    Text("Schlagwörter")
                } footer: {
                    Text("Mehrere Schlagwörter mit Komma trennen.")
                }

                Section("Standardinhalt") {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $content)
                            .frame(minHeight: 160)
                        if content.isEmpty {
                            Text("Vorformatierter Inhalt oder Textbausteine …")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
                }
            }
            .navigationTitle(template == nil ? "Vorlage anlegen" : "Vorlage bearbeiten")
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
        guard let template, !didLoad else { return }
        didLoad = true
        title = template.title
        content = template.templateContent
        category = template.category
        tagsText = template.tags.joined(separator: ", ")
    }

    private func save() {
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let resolvedCategoryRaw: String
        let resolvedCategoryRef: DocumentCategory?
        switch category {
        case .builtIn(let c):
            resolvedCategoryRaw = c.rawValue
            resolvedCategoryRef = nil
        case .custom(let c):
            resolvedCategoryRaw = Category.sonstiges.rawValue
            resolvedCategoryRef = c
        }

        if let template {
            template.title = title.trimmingCharacters(in: .whitespaces)
            template.templateContent = content
            template.categoryRaw = resolvedCategoryRaw
            template.categoryRef = resolvedCategoryRef
            template.tags = tags
            template.updatedAt = Date()
        } else {
            modelContext.insert(DocumentTemplate(
                title: title.trimmingCharacters(in: .whitespaces),
                templateContent: content,
                categoryRaw: resolvedCategoryRaw,
                tags: tags,
                categoryRef: resolvedCategoryRef
            ))
        }
        try? modelContext.save()
        dismiss()
    }
}
