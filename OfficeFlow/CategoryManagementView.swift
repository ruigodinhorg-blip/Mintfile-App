//
//  CategoryManagementView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

struct CategoryManagementView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DocumentCategory.createdAt) private var customCategories: [DocumentCategory]
    @Query(sort: \OfficeDocument.updatedAt, order: .reverse) private var documents: [OfficeDocument]

    @State private var showingAdd = false
    @State private var categoryToEdit: DocumentCategory?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header

                Text("Meine Kategorien")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)

                customCard

                VStack(alignment: .leading, spacing: 10) {
                    Text("Standard-Kategorien")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    builtInCard
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
            }
            .padding(.horizontal)
            .padding(.bottom, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                showingAdd = true
            } label: {
                Label("Kategorie hinzufügen", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(
                        RoundedRectangle(cornerRadius: 18)
                            .fill(Color.accentColor)
                    )
                    .foregroundStyle(.white)
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .sheet(isPresented: $showingAdd) {
            CategoryEditorView()
        }
        .sheet(item: $categoryToEdit) { category in
            CategoryEditorView(category: category)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Kategorien")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.primary)
            Text("Eigene Ordnung für deine Ablage")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    private var customCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if customCategories.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "folder.badge.plus")
                        .foregroundStyle(.tertiary)
                    Text("Noch keine eigenen Kategorien – lege deine erste an.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 18)
                .padding(.horizontal, 16)
            } else {
                ForEach(customCategories) { category in
                    categoryRow(DocCategory.custom(category))
                    if category != customCategories.last {
                        Divider()
                            .padding(.leading, 68)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var builtInCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Category.allCases) { builtIn in
                categoryRow(DocCategory.builtIn(builtIn))
                if builtIn != Category.allCases.last {
                    Divider()
                        .padding(.leading, 68)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func count(for category: DocCategory) -> Int {
        documents.filter { $0.category == category }.count
    }

    private func categoryRow(_ category: DocCategory) -> some View {
        NavigationLink {
            CategoryDocumentsView(category: category)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: category.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle().fill(category.color)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(category.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(count(for: category) == 1 ? "1 Dokument" : "\(count(for: category)) Dokumente")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if let custom = category.underlying {
                    Button {
                        categoryToEdit = custom
                    } label: {
                        Text("Bearbeiten")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                            .foregroundStyle(.tint)
                    }
                    .buttonStyle(.plain)
                }

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(.tertiaryLabel))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Dokumente einer Kategorie

struct CategoryDocumentsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \OfficeDocument.updatedAt, order: .reverse) private var documents: [OfficeDocument]

    let category: DocCategory

    private var categoryDocuments: [OfficeDocument] {
        documents.filter { $0.category == category }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if categoryDocuments.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray")
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(.tertiary)
                        Text("Keine Dokumente in dieser Kategorie")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 48)
                    .frame(maxWidth: .infinity)
                } else {
                    ForEach(categoryDocuments) { doc in
                        NavigationLink(value: doc) {
                            DocumentRow(document: doc)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(category.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Kategorie anlegen / bearbeiten

struct CategoryEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let category: DocumentCategory?

    @State private var name = ""
    @State private var iconName = "folder.fill"
    @State private var colorName = "blau"
    @State private var showingDeleteConfirm = false
    @State private var didLoad = false

    init(category: DocumentCategory? = nil) {
        self.category = category
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: 6)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("z. B. Versicherungen", text: $name)
                }

                Section("Symbol") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(CategoryIconPalette.all, id: \.self) { icon in
                            iconOption(icon)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Farbe") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(CategoryColorPalette.all, id: \.name) { entry in
                            colorOption(entry)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if category != nil {
                    Section {
                        Button(role: .destructive) {
                            showingDeleteConfirm = true
                        } label: {
                            Label("Kategorie löschen", systemImage: "trash")
                        }
                    } footer: {
                        Text("Dokumente in dieser Kategorie fallen auf „Sonstiges“ zurück. Die Standard-Kategorien bleiben erhalten.")
                    }
                }
            }
            .navigationTitle(category == nil ? "Neue Kategorie" : "Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sichern") { save() }
                        .font(.body.weight(.semibold))
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: loadExisting)
            .confirmationDialog(
                "Kategorie löschen?",
                isPresented: $showingDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Löschen", role: .destructive) { delete() }
                Button("Abbrechen", role: .cancel) {}
            } message: {
                Text("„\(name)“ wird entfernt. Dokumente in dieser Kategorie fallen auf „Sonstiges“ zurück.")
            }
        }
    }

    private func iconOption(_ icon: String) -> some View {
        let isSelected = iconName == icon
        return Button {
            iconName = icon
        } label: {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white : Color.secondary)
                .frame(width: 42, height: 42)
                .background(
                    Circle().fill(isSelected ? CategoryColorPalette.color(for: colorName) : Color(.tertiarySystemFill))
                )
        }
        .buttonStyle(.plain)
    }

    private func colorOption(_ entry: (name: String, color: Color)) -> some View {
        let isSelected = colorName == entry.name
        return Button {
            colorName = entry.name
        } label: {
            ZStack {
                Circle()
                    .fill(entry.color)
                    .frame(width: 42, height: 42)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func loadExisting() {
        guard let category, !didLoad else { return }
        didLoad = true
        name = category.name
        iconName = category.iconName
        colorName = category.colorName
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let category {
            category.name = trimmed
            category.iconName = iconName
            category.colorName = colorName
        } else {
            modelContext.insert(DocumentCategory(name: trimmed, iconName: iconName, colorName: colorName))
        }
        try? modelContext.save()
        dismiss()
    }

    private func delete() {
        guard let category else { return }
        modelContext.delete(category)
        try? modelContext.save()
        dismiss()
    }
}
