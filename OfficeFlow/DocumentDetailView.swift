//
//  DocumentDetailView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

struct DocumentDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let document: OfficeDocument
    // Vorschläge für den Ablageort: bereits vergebene Orte im Datenbestand.
    @Query private var allDocuments: [OfficeDocument]

    @State private var showingEdit = false
    @State private var showingDeleteConfirm = false
    @State private var photoSelection: [PhotosPickerItem] = []
    @State private var showingScanner = false
    @State private var showingViewer = false
    @State private var viewerIndex = 0
    @State private var attachmentToRemove: DocumentAttachment?
    @State private var showingRemoveConfirm = false
    @State private var shareItem: ShareItem?
    @State private var reminderOn = false
    @State private var showingPermissionAlert = false
    @State private var expandedOCR: Set<PersistentIdentifier> = []
    @State private var copiedOCR: PersistentIdentifier?
    // Ordnern der Thumbnail-Galerie: Während der Bearbeiten-Umschalter aktiv
    // ist, lassen sich Anhänge per Ziehen neu anordnen.
    @State private var isArrangingAttachments = false
    // Vorheriger Status: nötig, um Übergänge in den Erledigt-Zustand
    // (Genehmigt/Archiviert) zu erkennen und daraus die nächste
    // Wiederholung anzulegen.
    @State private var lastStatusRaw = ""
    // Duplizieren: Nach dem Anlegen der Kopie wird sie direkt geöffnet.
    @State private var duplicatedDocument: OfficeDocument?
    // Dokument-Kommentare: Notiz-Historie am Dokument.
    @State private var showingNewComment = false
    @State private var newCommentText = ""
    @State private var showingEditComment = false
    @State private var editedCommentText = ""
    @State private var editingComment: DocumentComment?
    // Physischer Ablageort: freier Text, beim Bestätigen gespeichert.
    @State private var storageLocationText = ""
    // Verknüpfte Dokumente: Auswahlliste zum Verknüpfen.
    @State private var showingLinkPicker = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerCard
                metaCard
                if !document.documentContent.isEmpty {
                    contentCard
                }
                linksCard
                commentsCard
                attachmentsCard
            }
            .padding()
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(document.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button {
                    if let url = DocumentPDFComposer.makePDF(for: [document]) {
                        shareItem = ShareItem(url: url)
                    }
                } label: {
                    Label("Als PDF exportieren", systemImage: "square.and.arrow.up")
                }
                Button {
                    printDocumentPDF()
                } label: {
                    Label("Drucken", systemImage: "printer")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy) { document.isFavorite.toggle() }
                    try? modelContext.save()
                } label: {
                    Label("Favorit", systemImage: document.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(document.isFavorite ? Color.yellow : Color.secondary)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showingEdit = true
                    } label: {
                        Label("Bearbeiten", systemImage: "pencil")
                    }
                    PhotosPicker(selection: $photoSelection, matching: .images) {
                        Label("Foto anhängen", systemImage: "photo.on.rectangle.angled")
                    }
                    Button {
                        showingScanner = true
                    } label: {
                        Label("Dokument scannen", systemImage: "doc.viewfinder")
                    }
                    Button {
                        showingLinkPicker = true
                    } label: {
                        Label("Verknüpfen", systemImage: "link")
                    }
                    Button {
                        duplicatedDocument = DocumentDuplicator.duplicate(document, in: modelContext)
                    } label: {
                        Label("Duplizieren", systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        showingDeleteConfirm = true
                    } label: {
                        Label("Löschen", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showingEdit) {
            DocumentFormView(document: document)
        }
        .sheet(isPresented: $showingLinkPicker) {
            LinkDocumentPicker(document: document)
        }
        .sheet(isPresented: $showingScanner) {
            DocumentScannerSheet { pages in
                addScanned(pages)
            }
        }
        .sheet(item: $shareItem) { item in
            ShareSheet(items: [item.url])
        }
        .navigationDestination(item: $duplicatedDocument) { copy in
            DocumentDetailView(document: copy)
        }
        .fullScreenCover(isPresented: $showingViewer) {
            AttachmentViewerView(attachments: document.attachmentList, startIndex: viewerIndex)
        }
        .onChange(of: photoSelection) { items in
            if !items.isEmpty {
                Task { await addPhotos(items) }
            }
        }
        .confirmationDialog(
            "Foto entfernen?",
            isPresented: $showingRemoveConfirm,
            titleVisibility: .visible
        ) {
            Button("Entfernen", role: .destructive) {
                if let attachment = attachmentToRemove {
                    modelContext.delete(attachment)
                    try? modelContext.save()
                }
                attachmentToRemove = nil
            }
            Button("Abbrechen", role: .cancel) { attachmentToRemove = nil }
        } message: {
            Text("Das Foto wird nur aus diesem Dokument entfernt.")
        }
        .confirmationDialog(
            "Dokument löschen?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("In den Papierkorb verschieben", role: .destructive) {
                withAnimation(.snappy) {
                    TrashBin.moveToTrash(document, in: modelContext)
                }
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("„\(document.title)“ bleibt 30 Tage im Papierkorb wiederherstellbar und wird danach endgültig entfernt.")
        }
        .alert("Benachrichtigungen deaktiviert", isPresented: $showingPermissionAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Aktiviere Benachrichtigungen für OfficeFlow in den Systemeinstellungen, um Erinnerungen zu erhalten.")
        }
        .alert("Neuer Kommentar", isPresented: $showingNewComment) {
            TextField("z. B. Kollegen am 12.10. vorgelegt", text: $newCommentText, axis: .vertical)
            Button("Speichern") { addComment() }
            Button("Abbrechen", role: .cancel) { newCommentText = "" }
        } message: {
            Text("Der Kommentar wird mit Datum am Dokument gespeichert.")
        }
        .alert("Kommentar bearbeiten",
               isPresented: $showingEditComment,
               presenting: editingComment) { comment in
            TextField("Kommentar", text: $editedCommentText, axis: .vertical)
            Button("Speichern") { updateComment(comment) }
            Button("Abbrechen", role: .cancel) {}
        } message: { _ in
            Text("Der Text der Notiz wird geändert, das Datum bleibt erhalten.")
        }
        .onAppear {
            reminderOn = document.reminderEnabled
            lastStatusRaw = document.statusRaw
            storageLocationText = document.storageLocation
        }
        .onChange(of: document.dueDate) { _ in
            guard reminderOn else { return }
            Task { await ReminderManager.schedule(for: document) }
        }
        .onChange(of: document.statusRaw) { newValue in
            handleStatusChange(newValue)
        }
    }

    // MARK: - Erinnerung

    private var reminderRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.badge")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text("Erinnerung")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Text("3 Tage vorher, am Fälligkeitstag und bei Überfälligkeit")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { reminderOn },
                set: { newValue in
                    if newValue {
                        Task { @MainActor in
                            await enableReminder()
                        }
                    } else {
                        disableReminder()
                    }
                }
            ))
            .labelsHidden()
        }
    }

    @MainActor
    private func enableReminder() async {
        let granted = await ReminderManager.requestAuthorization()
        guard granted else {
            reminderOn = false
            showingPermissionAlert = true
            return
        }
        document.reminderEnabled = true
        reminderOn = true
        try? modelContext.save()
        await ReminderManager.schedule(for: document)
    }

    private func disableReminder() {
        reminderOn = false
        document.reminderEnabled = false
        try? modelContext.save()
        Task { await ReminderManager.cancel(for: document) }
    }

    /// Ausgewählte Fotos verarbeiten, am Dokument speichern und die
    /// Auswahl danach zurücksetzen.
    private func addPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let rawData = try? await item.loadTransferable(type: Data.self) {
                let data = AttachmentStore.processedData(from: rawData)
                AttachmentStore.storeAttachment(data, for: document, in: modelContext)
            }
        }
        photoSelection = []
    }

    /// Statuswechsel verarbeiten: Beim Erledigen (Genehmigt/Archiviert)
    /// wird die Erinnerung entfernt; bei wiederkehrenden Fälligkeiten
    /// legt die App automatisch das nächste Dokument an.
    private func handleStatusChange(_ newValue: String) {
        let previous = lastStatusRaw.isEmpty ? document.statusRaw : lastStatusRaw
        lastStatusRaw = newValue

        let isFinished = newValue == DocStatus.genehmigt.rawValue
            || newValue == DocStatus.archiviert.rawValue
        let wasFinished = previous == DocStatus.genehmigt.rawValue
            || previous == DocStatus.archiviert.rawValue

        if isFinished, document.reminderEnabled {
            document.reminderEnabled = false
            reminderOn = false
            try? modelContext.save()
            Task { await ReminderManager.cancel(for: document) }
        }

        if isFinished, !wasFinished, document.recurrence != nil, document.dueDate != nil {
            RecurringDue.createNextDocument(for: document, in: modelContext)
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: document.category.icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 54, height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 15)
                            .fill(document.category.color)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(document.title)
                        .font(.title3.weight(.semibold))
                        .lineLimit(2)
                    Text(document.category.name)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            HStack(spacing: 8) {
                Label(document.status.rawValue, systemImage: document.status.icon)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(document.status.color.opacity(0.15)))
                    .foregroundStyle(document.status.color)

                if let due = document.dueDate {
                    Label("Fällig: \(due.formatted(date: .abbreviated, time: .omitted))",
                          systemImage: "clock")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(document.isOverdue ? Color.red.opacity(0.15) : Color.blue.opacity(0.12)))
                        .foregroundStyle(document.isOverdue ? Color.red : Color.blue)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var metaCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Details")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            if !document.fileNumber.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "number.square")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 22)
                    Text("Aktenzeichen")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(document.fileNumber)
                        .font(.subheadline.weight(.medium).monospacedDigit())
                }
            }

            // Physischer Ablageort: kleines Feld mit freiem Text und
            // Vorschlägen aus bereits vergebenen Ablageorten.
            storageLocationRow

            metaRow(icon: "calendar.badge.plus", label: "Erstellt",
                    value: document.createdAt.formatted(date: .abbreviated, time: .shortened))
            metaRow(icon: "pencil.line", label: "Aktualisiert",
                    value: document.updatedAt.formatted(date: .abbreviated, time: .shortened))

            if document.dueDate != nil {
                Divider()
                reminderRow
            }

            if !document.tags.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "tag")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: 22)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(document.tags, id: \.self) { tag in
                                Text(tag)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Inhalt")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            Text(document.documentContent)
                .font(.body)
                .foregroundStyle(.primary)
                .lineSpacing(5)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var attachmentsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Anhänge")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                if !document.attachmentList.isEmpty {
                    Text("\(document.attachmentList.count)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundStyle(.tint)
                }
                Spacer()
                Button {
                    showingScanner = true
                } label: {
                    Label("Scannen", systemImage: "doc.viewfinder")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                PhotosPicker(selection: $photoSelection, matching: .images) {
                    Label("Foto", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
                if !document.attachmentList.isEmpty {
                    Button {
                        exportAttachmentsPDF()
                    } label: {
                        Label("PDF", systemImage: "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                    Button {
                        printAttachmentsPDF()
                    } label: {
                        Label("Drucken", systemImage: "printer")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                }
                if document.attachmentList.count > 1 {
                    Button {
                        withAnimation(.snappy) { isArrangingAttachments.toggle() }
                    } label: {
                        Label("Ordnern", systemImage: isArrangingAttachments ? "checkmark" : "arrow.up.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isArrangingAttachments ? Color.green : Color.accentColor)
                    }
                }
            }

            if document.attachmentList.isEmpty {
                VStack(spacing: 10) {
                    Button {
                        showingScanner = true
                    } label: {
                        VStack(spacing: 10) {
                            Image(systemName: "doc.viewfinder")
                                .font(.system(size: 30, weight: .light))
                                .foregroundStyle(.tint)
                            Text("Dokument scannen")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.tint)
                            Text("Seiten werden automatisch erkannt und gerade geschnitten")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                                .foregroundStyle(Color.accentColor.opacity(0.6))
                        )
                    }
                    .buttonStyle(.plain)

                    PhotosPicker(selection: $photoSelection, matching: .images) {
                        Label("Stattdessen Foto auswählen", systemImage: "photo")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10)],
                          spacing: 10) {
                    ForEach(Array(document.attachmentList.enumerated()), id: \.element.persistentModelID) { index, attachment in
                        attachmentThumbnail(attachment, index: index)
                    }
                }

                if isArrangingAttachments {
                    Label("Seiten ziehen, um die Reihenfolge zu ändern – sie gilt für den Betrachter und das PDF.",
                          systemImage: "hand.draw")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ocrSection
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func addScanned(_ pages: [UIImage]) {
        guard !pages.isEmpty else { return }
        for page in pages {
            let raw = page.jpegData(compressionQuality: 0.9) ?? Data()
            let data = AttachmentStore.processedData(from: raw, maxDimension: 2000)
            AttachmentStore.storeAttachment(data, for: document, in: modelContext)
        }
    }

    /// Anhänge neu anordnen: Das gezogene Thumbnail wird an die Position
    /// des Zielfelds verschoben. Die neue Ordnung gilt für Vollbild-Viewer
    /// und zusammengeführtes PDF und wird mit dem Dokument gespeichert.
    private func moveAttachment(_ attachment: DocumentAttachment, to targetIndex: Int) {
        withAnimation(.snappy) {
            AttachmentStore.moveAttachment(attachment, to: targetIndex, in: document, context: modelContext)
        }
    }

    /// Alle Anhänge als ein zusammengeführtes PDF exportieren.
    private func exportAttachmentsPDF() {
        if let url = DocumentPDFComposer.makeAttachmentPDF(for: document) {
            shareItem = ShareItem(url: url)
        }
    }

    /// Dokument als PDF erzeugen und direkt im iOS-Druckdialog drucken.
    private func printDocumentPDF() {
        if let url = DocumentPDFComposer.makePDF(for: [document]) {
            DocumentPrinter.present(url: url, jobName: document.title)
        }
    }

    /// Zusammengeführtes Anhang-PDF erzeugen und direkt drucken.
    private func printAttachmentsPDF() {
        if let url = DocumentPDFComposer.makeAttachmentPDF(for: document) {
            DocumentPrinter.present(url: url, jobName: document.title)
        }
    }

    // MARK: - Erkannter Text (Texterkennung)

    private var ocrSection: some View {
        let withText = Array(document.attachmentList.enumerated())
            .filter { !$0.element.ocrText.isEmpty }
        return Group {
            if !withText.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Erkannter Text", systemImage: "text.viewfinder")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)

                    ForEach(withText, id: \.element.persistentModelID) { index, attachment in
                        ocrRow(attachment, attachmentNumber: index + 1)
                    }
                }
            }
        }
    }

    private func ocrRow(_ attachment: DocumentAttachment, attachmentNumber: Int) -> some View {
        let id = attachment.persistentModelID
        let isExpanded = expandedOCR.contains(id)
        let isCopied = copiedOCR == id
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) {
                    if isExpanded {
                        expandedOCR.remove(id)
                    } else {
                        expandedOCR.insert(id)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text.viewfinder")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tint)
                    Text("Anhang \(attachmentNumber)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Text(attachment.ocrText)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .lineSpacing(3)
                    .textSelection(.enabled)

                Button {
                    UIPasteboard.general.string = attachment.ocrText
                    copiedOCR = id
                    Task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        guard copiedOCR == id else { return }
                        copiedOCR = nil
                    }
                } label: {
                    Label(isCopied ? "Kopiert" : "Kopieren",
                          systemImage: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(.tertiarySystemGroupedBackground))
        )
    }

    private func attachmentThumbnail(_ attachment: DocumentAttachment, index: Int) -> some View {
        Group {
            if attachment.isPDF {
                ZStack(alignment: .bottomLeading) {
                    if let thumbnail = attachment.pdfThumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        Rectangle()
                            .fill(Color(.tertiarySystemFill))
                            .overlay(
                                Image(systemName: "doc.richtext")
                                    .font(.system(size: 24))
                                    .foregroundStyle(.tertiary)
                            )
                    }
                    Label("PDF", systemImage: "doc.richtext.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.55)))
                        .foregroundStyle(.white)
                        .padding(6)
                }
            } else if let image = attachment.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Rectangle().fill(Color(.tertiarySystemFill))
                    Image(systemName: "photo")
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(height: 96)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .overlay(alignment: .topTrailing) {
            if isArrangingAttachments {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Circle().fill(Color.accentColor))
                    .padding(4)
            }
        }
        .onTapGesture {
            viewerIndex = index
            showingViewer = true
        }
        .onDrag {
            // Nur im Ordnern-Modus wird gezogen: Quelle ist die
            // Position des Thumbnails zum Zeitpunkt des Zugriffs.
            isArrangingAttachments
                ? NSItemProvider(object: NSString(string: String(index)))
                : NSItemProvider()
        }
        .onDrop(of: [UTType.text], isTargeted: nil) { providers in
            guard isArrangingAttachments, let provider = providers.first else { return false }
            provider.loadObject(ofClass: NSString.self) { object, _ in
                guard let string = object as? String,
                      let sourceIndex = Int(string),
                      document.attachmentList.indices.contains(sourceIndex) else { return }
                Task { @MainActor in
                    moveAttachment(document.attachmentList[sourceIndex], to: index)
                }
            }
            return true
        }
        .contextMenu {
            Button(role: .destructive) {
                attachmentToRemove = attachment
                showingRemoveConfirm = true
            } label: {
                Label("Entfernen", systemImage: "trash")
            }
        }
    }

    // MARK: - Ablageort

    /// Bereits vergebene Ablageorte im Datenbestand (ohne den des
    /// aktuellen Dokuments) – als antippbare Vorschläge.
    private var locationSuggestions: [String] {
        let trimmed = document.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        let used = allDocuments
            .map { $0.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != trimmed }
        return Array(Set(used)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    private var storageLocationRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "archivebox")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Ablageort")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    TextField("z. B. Schrank B, Ordner 12", text: $storageLocationText)
                        .font(.subheadline.weight(.medium))
                        .onSubmit { saveStorageLocation() }
                }
            }

            if !locationSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("Vorschläge:")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        ForEach(locationSuggestions, id: \.self) { location in
                            Button {
                                storageLocationText = location
                                saveStorageLocation()
                            } label: {
                                Label(location, systemImage: "archivebox")
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                                    .foregroundStyle(.tint)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    /// Speichert den eingegebenen Ablageort am Dokument (freier Text,
    /// mit dem Dokument synchronisiert).
    private func saveStorageLocation() {
        let text = storageLocationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text != document.storageLocation else { return }
        withAnimation(.snappy) { document.storageLocation = text }
        document.updatedAt = Date()
        try? modelContext.save()
    }

    private func metaRow(icon: String, label: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 22)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.medium))
        }
    }

    // MARK: - Verknüpfte Dokumente

    /// Karte mit den verknüpften Dokumenten: antippbare Liste mit Titel
    /// und Aktenzeichen, Antippen springt zum verknüpften Dokument, das
    /// Lösen der Verknüpfung erfolgt über das Kontextmenü.
    private var linksCard: some View {
        let linked = DocumentLinking.linkedDocuments(of: document, in: allDocuments)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Verknüpfungen")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                if !linked.isEmpty {
                    Text("\(linked.count)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundStyle(.tint)
                }
                Spacer()
                Button {
                    showingLinkPicker = true
                } label: {
                    Label("Verknüpfen", systemImage: "link")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }

            if linked.isEmpty {
                Text("Noch keine Verknüpfungen. Verknüpfe zusammengehörige Dokumente – z. B. Rechnung und Vertrag.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(linked) { linkedDoc in
                        linkedRow(linkedDoc)
                        if linkedDoc != linked.last {
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    /// Zeile eines verknüpften Dokuments: Symbol, Titel und Aktenzeichen.
    /// Antippen springt zum Dokument, das Kontextmenü löst die Verknüpfung.
    private func linkedRow(_ linkedDoc: OfficeDocument) -> some View {
        NavigationLink(value: linkedDoc) {
            HStack(spacing: 12) {
                Image(systemName: linkedDoc.category.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(linkedDoc.category.color)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(linkedDoc.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !linkedDoc.fileNumber.isEmpty {
                        Text("AZ \(linkedDoc.fileNumber)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                withAnimation(.snappy) {
                    DocumentLinking.unlink(document, from: linkedDoc, in: modelContext)
                }
            } label: {
                Label("Verknüpfung lösen", systemImage: "link.slash")
            }
        }
    }

    // MARK: - Kommentare (Notiz-Historie)

    /// Karte mit der Notiz-Historie unter dem Inhalt: Kommentare mit Datum,
    /// antippbar zum Bearbeiten, Löschen über das Kontextmenü.
    private var commentsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Kommentare")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                if !document.commentList.isEmpty {
                    Text("\(document.commentList.count)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        .foregroundStyle(.tint)
                }
                Spacer()
                Button {
                    newCommentText = ""
                    showingNewComment = true
                } label: {
                    Label("Neu", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }

            if document.commentList.isEmpty {
                Text("Noch keine Kommentare. Halte fest, was zu diesem Dokument passiert – z. B. „Kollegen am 12.10. vorgelegt“.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(document.commentList) { comment in
                        commentRow(comment)
                        if comment != document.commentList.last {
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func commentRow(_ comment: DocumentComment) -> some View {
        Button {
            editingComment = comment
            editedCommentText = comment.text
            showingEditComment = true
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "text.bubble")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(comment.text)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    Text(comment.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editingComment = comment
                editedCommentText = comment.text
                showingEditComment = true
            } label: {
                Label("Bearbeiten", systemImage: "pencil")
            }
            Button(role: .destructive) {
                deleteComment(comment)
            } label: {
                Label("Löschen", systemImage: "trash")
            }
        }
    }

    private func addComment() {
        let text = newCommentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        withAnimation(.snappy) {
            document.comments.append(DocumentComment(text: text))
        }
        document.updatedAt = Date()
        try? modelContext.save()
        newCommentText = ""
    }

    private func updateComment(_ comment: DocumentComment) {
        let text = editedCommentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = document.comments.firstIndex(where: { $0.id == comment.id }),
              !text.isEmpty else { return }
        withAnimation(.snappy) {
            document.comments[index].text = text
        }
        document.updatedAt = Date()
        try? modelContext.save()
        editingComment = nil
    }

    private func deleteComment(_ comment: DocumentComment) {
        withAnimation(.snappy) {
            document.comments.removeAll { $0.id == comment.id }
        }
        document.updatedAt = Date()
        try? modelContext.save()
        editingComment = nil
    }
}


// MARK: - Verknüpfen: Dokument auswählen

/// Liste zur Auswahl eines Verknüpfungspartners: alle Dokumente, die noch
/// nicht mit dem aktuellen verknüpft sind, durchsuchbar und alphabetisch
/// sortiert. Ein Tipp verknüpft beidseitig und schließt die Liste.
struct LinkDocumentPicker: View {
    let document: OfficeDocument

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \OfficeDocument.title) private var allDocuments: [OfficeDocument]

    @State private var searchText = ""

    private var candidates: [OfficeDocument] {
        let base = DocumentLinking.linkCandidates(for: document, in: allDocuments)
        guard !searchText.isEmpty else { return base }
        return base.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.fileNumber.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            List(candidates) { candidate in
                Button {
                    DocumentLinking.link(document, with: candidate, in: modelContext)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: candidate.category.icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(candidate.category.color)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(candidate.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                Text(candidate.category.name)
                                if !candidate.fileNumber.isEmpty {
                                    Text("AZ \(candidate.fileNumber)")
                                        .monospacedDigit()
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "link")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tint)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $searchText, prompt: "Dokument suchen")
            .navigationTitle("Verknüpfen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
            .overlay {
                if candidates.isEmpty {
                    ContentUnavailableView(
                        searchText.isEmpty ? "Keine Dokumente" : "Keine Treffer",
                        systemImage: "link",
                        description: Text(searchText.isEmpty
                            ? "Alle Dokumente sind bereits verknüpft."
                            : "Kein Dokument passt zur Suche.")
                    )
                }
            }
        }
    }
}

// MARK: - Vollbild-Betrachter

struct AttachmentViewerView: View {
    let attachments: [DocumentAttachment]
    @State var startIndex: Int
    @Environment(\.dismiss) private var dismiss

    @State private var index: Int = 0
    @State private var didAppear = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()

            TabView(selection: Binding(
                get: { didAppear ? index : startIndex },
                set: { index = $0 }
            )) {
                ForEach(Array(attachments.enumerated()), id: \.element.persistentModelID) { i, attachment in
                    viewerImage(attachment)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            HStack {
                Text("Foto \(min(index, attachments.count - 1) + 1) von \(attachments.count)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Fertig")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .onAppear { didAppear = true }
        .onTapGesture { dismiss() }
    }

    @ViewBuilder
    private func viewerImage(_ attachment: DocumentAttachment) -> some View {
        if attachment.isPDF, let pdfDocument = attachment.pdfDocument {
            PDFKitView(document: pdfDocument)
                .padding(.vertical, 40)
        } else if let image = attachment.image {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        } else {
            ContentUnavailableView("Anhang nicht verfügbar", systemImage: "photo")
        }
    }
}
