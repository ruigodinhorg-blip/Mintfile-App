//
//  LetterTemplatesView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

// MARK: - Briefvorlagen

/// Bildschirm zur Verwaltung wiederverwendbarer Briefvorlagen: anlegen,
/// bearbeiten und löschen. Jede Vorlage enthält Betreff, Brieftext-
/// Grundgerüst und eine Porto-Vorauswahl.
struct LetterTemplatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LetterTemplate.updatedAt, order: .reverse)
    private var templates: [LetterTemplate]

    @State private var searchText = ""
    @State private var showingNew = false
    @State private var editingTemplate: LetterTemplate?

    private var filteredTemplates: [LetterTemplate] {
        guard !searchText.isEmpty else { return templates }
        return templates.filter { template in
            template.name.localizedCaseInsensitiveContains(searchText)
                || template.subject.localizedCaseInsensitiveContains(searchText)
                || template.templateBody.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if filteredTemplates.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 0) {
                        ForEach(filteredTemplates) { template in
                            templateRow(template)
                            if template != filteredTemplates.last {
                                Divider().padding(.leading, 62)
                            }
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                }
            }
            .padding(.horizontal)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Briefvorlagen")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, prompt: "Vorlage durchsuchen")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingNew = true
                } label: {
                    Label("Neue Briefvorlage", systemImage: "plus.circle.fill")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                showingNew = true
            } label: {
                Label("Vorlage anlegen", systemImage: "plus")
                    .font(.headline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
            .padding(.bottom, 4)
        }
        .sheet(isPresented: $showingNew) {
            LetterTemplateFormView()
        }
        .sheet(item: $editingTemplate) { template in
            LetterTemplateFormView(template: template)
        }
    }

    // MARK: - Zeilen & Zustände

    private func templateRow(_ template: LetterTemplate) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "envelope.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.accentColor))

            VStack(alignment: .leading, spacing: 4) {
                Text(template.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(template.preview.isEmpty ? template.subject : template.preview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if let postage = template.postage {
                    Text("\(postage.rawValue) · \(postage.price)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundStyle(Color.accentColor)
                }
            }

            Spacer(minLength: 8)

            Menu {
                Button {
                    editingTemplate = template
                } label: {
                    Label("Bearbeiten", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    delete(template)
                } label: {
                    Label("Löschen", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            editingTemplate = template
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "envelope")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 96, height: 96)
                .background(
                    RoundedRectangle(cornerRadius: 24)
                        .fill(Color(.tertiarySystemFill))
                )
            Text("Noch keine Briefvorlagen")
                .font(.headline)
            Text("Lege eine Vorlage an und starte Briefe schneller.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }

    private func delete(_ template: LetterTemplate) {
        modelContext.delete(template)
        try? modelContext.save()
    }
}

// MARK: - Vorlagen-Formular

/// Formular zum Anlegen und Bearbeiten einer Briefvorlage: Name, Betreff,
/// Brieftext-Grundgerüst und Porto-Vorauswahl.
struct LetterTemplateFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Vorhandene Vorlage zum Bearbeiten; nil = neue Vorlage.
    var template: LetterTemplate?

    @State private var name = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var postage: PostageFormat?

    private var isReady: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, z. B. Mahnung 1. Stufe", text: $name)
                } header: {
                    Text("Vorlage")
                } footer: {
                    Text("Der Name hilft dir, die Vorlage beim Briefschreiben schnell zu finden.")
                }

                Section("Brief") {
                    TextField("Betreff", text: $subject)
                    TextField("Brieftext-Grundgerüst …", text: $bodyText, axis: .vertical)
                        .lineLimit(8 ... 16)
                }

                Section {
                    Picker("Porto-Vorauswahl", selection: $postage) {
                        Text("Kein Porto-Feld").tag(PostageFormat?.none)
                        ForEach(PostageFormat.allCases) { format in
                            Text("\(format.rawValue) · \(format.price)")
                                .tag(PostageFormat?.some(format))
                        }
                    }
                } header: {
                    Text("Porto")
                } footer: {
                    Text("Das Porto wird beim Briefschreiben vorausgewählt – der Empfänger bleibt frei und wird separat gewählt.")
                }
            }
            .navigationTitle(template == nil ? "Neue Vorlage" : "Vorlage bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Speichern") { save() }
                        .disabled(!isReady)
                }
            }
            .onAppear(perform: load)
        }
    }

    // MARK: - Logik

    private func load() {
        guard let template else { return }
        name = template.name
        subject = template.subject
        bodyText = template.templateBody
        postage = template.postage
    }

    private func save() {
        let now = Date()
        if let template {
            template.name = name
            template.subject = subject
            template.templateBody = bodyText
            template.postage = postage
            template.updatedAt = now
        } else {
            modelContext.insert(LetterTemplate(
                name: name,
                subject: subject,
                templateBody: bodyText,
                postageFormat: postage?.rawValue,
                createdAt: now,
                updatedAt: now
            ))
        }
        try? modelContext.save()
        dismiss()
    }
}
