//
//  ContentView.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    // iPad-Erkennung: In regelmäßiger Breite (iPad) nutzt die App ein
    // Sidebar-Layout, auf dem iPhone bleibt das kompakte Layout.
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Query(sort: \OfficeDocument.updatedAt, order: .reverse)
    private var allDocuments: [OfficeDocument]
    @Query(sort: \DocumentCategory.createdAt)
    private var customCategories: [DocumentCategory]

    /// Alle Dokumente, die nicht im Papierkorb liegen.
    private var documents: [OfficeDocument] {
        allDocuments.filter { !$0.isDeleted }
    }

    private var trashedDocuments: [OfficeDocument] {
        allDocuments.filter { $0.isDeleted }
    }

    @State private var searchText = ""
    @State private var selectedCategory: DocCategory?
    @State private var selectedStatus: DocStatus?
    @State private var selectedTag: String?
    @State private var selectedLocation: String?
    @State private var showingAdd = false
    @State private var showingCategories = false
    @State private var isSelectionMode = false
    @State private var selectedDocIDs = Set<PersistentIdentifier>()
    @State private var shareItem: ShareItem?
    @State private var crashStep: String?
    @State private var showAllDue = false
    // Sicherheitseinstellungen (App-Sperre)
    @State private var showingSecurity = false
    // Startbildschirm-Reihenfolge anpassen
    @State private var showingLayout = false
    // Schnell-Scan: Kamera direkt öffnen, danach minimales Formular.
    @State private var showingQuickScan = false
    @State private var scannedPages: [UIImage] = []
    @State private var showingQuickScanForm = false
    // Duplizieren: Nach dem Anlegen der Kopie wird sie direkt geöffnet.
    @State private var duplicatedDocument: OfficeDocument?
    // Backup als ZIP: während der Erzeugung erscheint ein Fortschritts-Hinweis.
    @State private var isBackingUp = false
    // Sortierung der Dokumentliste: bleibt bis zum App-Neustart erhalten.
    @State private var sortOrder = DocumentSortOrder.stored

    private var allCategories: [DocCategory] {
        Category.allCases.map { DocCategory.builtIn($0) }
            + customCategories.map { DocCategory.custom($0) }
    }

    private var filteredDocuments: [OfficeDocument] {
        let matches = documents.filter { doc in
            let matchesSearch = searchText.isEmpty
                || doc.title.localizedCaseInsensitiveContains(searchText)
                || doc.documentContent.localizedCaseInsensitiveContains(searchText)
                || doc.tags.contains { $0.localizedCaseInsensitiveContains(searchText) }
                // Auch das Aktenzeichen ist durchsuchbar.
                || doc.fileNumber.localizedCaseInsensitiveContains(searchText)
                // Auch der physische Ablageort ist durchsuchbar.
                || doc.storageLocation.localizedCaseInsensitiveContains(searchText)
                // Auch der per Texterkennung erfasste Inhalt von Scans und
                // Foto-Anhängen ist durchsuchbar – so findet man gescannte
                // Belege über ihren Inhalt.
                || doc.attachmentList.contains { $0.ocrText.localizedCaseInsensitiveContains(searchText) }
            let matchesCategory = selectedCategory == nil || doc.category == selectedCategory
            let matchesStatus = selectedStatus == nil || doc.status == selectedStatus
            let matchesTag = selectedTag == nil || doc.tags.contains { $0.caseInsensitiveCompare(selectedTag!) == .orderedSame }
            let trimmedLocation = doc.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesLocation = selectedLocation == nil || trimmedLocation.caseInsensitiveCompare(selectedLocation!) == .orderedSame
            return matchesSearch && matchesCategory && matchesStatus && matchesTag && matchesLocation
        }
        return sortOrder.sort(matches)
    }

    /// Alle Schlagwörter, die im Datenbestand vorkommen – alphabetisch und
    /// ohne Dubletten, als Grundlage der Filterchips.
    private var availableTags: [String] {
        let tags = documents.flatMap { $0.tags }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Array(Set(tags)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    /// Alle bereits vergebenen Ablageorte im Datenbestand – alphabetisch
    /// und ohne Dubletten, als Grundlage der Filterchips.
    private var availableLocations: [String] {
        let locations = documents.map { $0.storageLocation }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return Array(Set(locations)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    private var dueSoonCount: Int {
        documents.filter { doc in
            guard let due = doc.dueDate else { return false }
            return due >= Calendar.current.startOfDay(for: Date())
                && doc.status != .archiviert && doc.status != .genehmigt
        }.count
    }

    var body: some View {
        if hSizeClass == .regular {
            // iPad: Sidebar mit den Bereichen, Dokumentliste im Detail.
            iPadSplitView
        } else {
            NavigationStack {
                mainContent
            }
        }
    }

    /// iPad-Layout: Die Bereiche (Papierkorb, Auto-Ablage, Kategorien,
    /// Auswertung, Briefe, Vorlagen) liegen in einer Seitenleiste; die
    /// Dokumentliste füllt die Detailspalte und behält alle Funktionen.
    private var iPadSplitView: some View {
        NavigationSplitView {
            sidebar
                .navigationTitle("Mintfile")
        } detail: {
            NavigationStack {
                mainContent
            }
        }
    }

    private var sidebar: some View {
        List {
            Section {
                NavigationLink {
                    TrashView()
                } label: {
                    Label("Papierkorb", systemImage: "trash.fill")
                        .overlay(alignment: .topTrailing) {
                            if !trashedDocuments.isEmpty {
                                Text("\(trashedDocuments.count)")
                                    .font(.caption2.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(Color.red))
                                    .offset(x: 11, y: -9)
                            }
                        }
                }
                NavigationLink {
                    AutoFilingView()
                } label: {
                    Label("Auto-Ablage", systemImage: "arrow.down.doc.fill")
                }
                NavigationLink {
                    CategoryManagementView()
                } label: {
                    Label("Kategorien verwalten", systemImage: "folder.fill")
                }
                NavigationLink {
                    StatisticsView()
                } label: {
                    Label("Auswertung", systemImage: "chart.bar.fill")
                }

                if UserDefaults.standard.integer(forKey: "officeflow.schemaVariant") < 2 {
                    NavigationLink {
                        LettersView()
                    } label: {
                        Label("Briefe", systemImage: "envelope.fill")
                    }
                }

                if UserDefaults.standard.integer(forKey: "officeflow.schemaVariant") < 1 {
                    NavigationLink {
                        TemplatesView()
                    } label: {
                        Label("Vorlagen", systemImage: "square.stack.3d.up.fill")
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder
    private var mainContent: some View {
        ScrollView {
                LazyVStack(spacing: 12) {
                    if let crashStep {
                        crashBanner(crashStep)
                    }
                    summaryCard
                    // Sektionen des Startbildschirms in der vom Nutzer
                    // gewählten Reihenfolge – abschaltbar per Einstellung.
                    ForEach(StartScreenLayout.order) { section in
                        switch section {
                        case .favorites:
                            if StartScreenLayout.isActive(section), !favoriteDocuments.isEmpty {
                                favoritesCard
                            }
                        case .quickScan:
                            if StartScreenLayout.isActive(section), DocumentScannerSheet.isSupported {
                                quickScanButton
                            }
                        case .due:
                            if StartScreenLayout.isActive(section), !dueDocuments.isEmpty {
                                dueSection
                            }
                        case .filters:
                            if StartScreenLayout.isActive(section) {
                                filterBars
                            }
                        }
                    }

                    if filteredDocuments.isEmpty {
                        emptyState
                    } else {
                        // Alle Dokumente in einer dichten Liste – so passt viel
                        // auf einen Blick auf den Bildschirm.
                        VStack(spacing: 0) {
                            ForEach(filteredDocuments) { doc in
                                if isSelectionMode {
                                    Button {
                                        toggleSelection(doc)
                                    } label: {
                                        HStack(spacing: 12) {
                                            selectionIndicator(isSelected: selectedDocIDs.contains(doc.persistentModelID))
                                            compactDocumentRow(doc)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    NavigationLink(value: doc) {
                                        compactDocumentRow(doc)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { favoriteContextMenuItem(doc)
                                        duplicateContextMenuItem(doc)
                                    }
                                }
                                if doc != filteredDocuments.last {
                                    Divider().padding(.leading, 54)
                                }
                            }
                        }
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color(.secondarySystemGroupedBackground))
                        )
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
                // Auf dem iPad wird der Inhaltsbereich breiter genutzt.
                .frame(maxWidth: hSizeClass == .regular ? 920 : 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .overlay {
                if isBackingUp {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Backup wird erstellt …")
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(20)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.secondarySystemGroupedBackground))
                            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                    )
                    .padding(32)
                }
            }
            .navigationTitle("Mintfile")
            .searchable(text: $searchText, prompt: "Dokumente durchsuchen")
            .navigationDestination(for: OfficeDocument.self) { doc in
                DocumentDetailView(document: doc)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    // Auf dem iPad liegen diese Bereiche in der Sidebar;
                    // sie erscheinen nur auf dem iPhone als Toolbar-Buttons.
                    if hSizeClass != .regular {
                    NavigationLink {
                        TrashView()
                    } label: {
                        Label("Papierkorb", systemImage: "trash.fill")
                            .overlay(alignment: .topTrailing) {
                                if !trashedDocuments.isEmpty {
                                    Text("\(trashedDocuments.count)")
                                        .font(.caption2.weight(.bold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.red))
                                        .offset(x: 11, y: -9)
                                }
                            }
                    }
                    NavigationLink {
                        AutoFilingView()
                    } label: {
                        Label("Auto-Ablage", systemImage: "arrow.down.doc.fill")
                    }

                    Button {
                        showingCategories = true
                    } label: {
                        Label("Kategorien verwalten", systemImage: "folder.fill")
                    }

                    NavigationLink {
                        StatisticsView()
                    } label: {
                        Label("Auswertung", systemImage: "chart.bar.fill")
                    }

                    if UserDefaults.standard.integer(forKey: "officeflow.schemaVariant") < 2 {
                        NavigationLink {
                            LettersView()
                        } label: {
                            Label("Briefe", systemImage: "envelope.fill")
                        }
                    }

                    if UserDefaults.standard.integer(forKey: "officeflow.schemaVariant") < 1 {
                        NavigationLink {
                            TemplatesView()
                        } label: {
                            Label("Vorlagen", systemImage: "square.stack.3d.up.fill")
                        }
                    }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            if let url = UserManualPDF.makePDF() {
                                shareItem = ShareItem(url: url)
                            }
                        } label: {
                            Label("Bedienungsanleitung", systemImage: "book.fill")
                        }

                        Button {
                            if let url = AppDescriptionPDF.makePDF() {
                                shareItem = ShareItem(url: url)
                            }
                        } label: {
                            Label("App-Beschreibung als PDF", systemImage: "info.circle")
                        }
                    } label: {
                        Label("PDF", systemImage: "doc.richtext")
                    }

                    Button {
                        showingLayout = true
                    } label: {
                        Label("Startbildschirm anpassen", systemImage: "slider.horizontal.3")
                    }

                    Menu {
                        Button {
                            makeBackup()
                        } label: {
                            Label("Backup erstellen", systemImage: "archivebox.fill")
                        }
                        .disabled(documents.isEmpty || isBackingUp)

                        // Beispiel-Backup aus der App: sofort speicherbar –
                        // auch ohne eigene Dokumente, z. B. zum Ausprobieren
                        // des Speicherns in „Dateien".
                        Button {
                            let url = Bundle.main.url(forResource: "Mintfile-Backup", withExtension: "zip")
                                ?? Bundle.main.url(forResource: "Mintfile-Backup",
                                                   withExtension: "zip",
                                                   subdirectory: "Resources")
                            if let url {
                                shareItem = ShareItem(url: url)
                            }
                        } label: {
                            Label("Beispiel-Backup speichern", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        Label("Backup als ZIP", systemImage: "archivebox.fill")
                    }
                    .disabled(isBackingUp)

                    Menu {
                        Picker("Sortierung", selection: $sortOrder) {
                            ForEach(DocumentSortOrder.allCases) { order in
                                Label(order.label, systemImage: order.icon)
                                    .tag(order)
                            }
                        }
                    } label: {
                        Label("Sortieren", systemImage: "arrow.up.arrow.down")
                    }

                    Button {
                        showingSecurity = true
                    } label: {
                        Label("Sicherheit",
                              systemImage: AppLockManager.isEnabled ? "lock.fill" : "lock.open")
                    }

                    Button {
                        if isSelectionMode {
                            exitSelectionMode()
                        } else {
                            isSelectionMode = true
                        }
                    } label: {
                        Label(isSelectionMode ? "Auswahl beenden" : "Auswählen",
                              systemImage: isSelectionMode ? "xmark.circle" : "checkmark.circle")
                    }
                    .disabled(documents.isEmpty)

                    Button {
                        showingAdd = true
                    } label: {
                        Label("Neues Dokument", systemImage: "plus.circle.fill")
                    }
                    .disabled(isSelectionMode)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isSelectionMode {
                    selectionBar
                }
            }
            .navigationDestination(isPresented: $showingCategories) {
                CategoryManagementView()
            }
            .sheet(isPresented: $showingAdd) {
                DocumentFormView()
            }
            .fullScreenCover(isPresented: $showingQuickScan) {
                DocumentScannerSheet { pages in
                    scannedPages = pages
                    if !pages.isEmpty {
                        // Erst das Entfernen der Scan-Kamera abwarten,
                        // dann das minimale Formular präsentieren.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            showingQuickScanForm = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showingQuickScanForm) {
                QuickScanView(pages: scannedPages)
            }
            .sheet(item: $shareItem) { item in
                ShareSheet(items: [item.url])
            }
            .sheet(isPresented: $showingSecurity) {
                SecuritySettingsView(documents: documents)
            }
            .sheet(isPresented: $showingLayout) {
                StartScreenSettingsView()
            }
            .onChange(of: sortOrder) { _, newValue in
                // Gewählte Sortierung merken, damit sie bis zum
                // App-Neustart erhalten bleibt.
                DocumentSortOrder.save(newValue)
            }
            .navigationDestination(item: $duplicatedDocument) { copy in
                DocumentDetailView(document: copy)
            }
            .onAppear {
                seedIfNeeded()
                UserDefaults.standard.set("ui", forKey: "officeflow.launchStep")
                if UserDefaults.standard.bool(forKey: "officeflow.launchCrashed") {
                    crashStep = UserDefaults.standard.string(forKey: "officeflow.crashStep")
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // App wurde erfolgreich geöffnet: Erfolg bestätigen, damit ab
                // dem nächsten Start wieder die volle Funktion läuft.
                if phase == .active {
                    UserDefaults.standard.set(true, forKey: "officeflow.didLaunchOK")
                    // Der Absturz-Marker wird erst entfernt, wenn die App einige
                    // Sekunden stabil lief – so erkennt der nächste Start auch
                    // späte Abstürze (z. B. beim Aufbau der iCloud-Synchronisierung).
                    Task {
                        try? await Task.sleep(nanoseconds: 8_000_000_000)
                        guard !Task.isCancelled else { return }
                        UserDefaults.standard.set(false, forKey: "officeflow.launchCrashed")
                        UserDefaults.standard.set(0, forKey: "officeflow.crashStreak")
                        UserDefaults.standard.set("stable", forKey: "officeflow.launchStep")
                        // Die aktuelle Sicherheitsstufe hat sich bewährt und
                        // bleibt bis zur endgültigen Reparatur aktiv.
                        UserDefaults.standard.set(
                            UserDefaults.standard.integer(forKey: "officeflow.schemaVariant"),
                            forKey: "officeflow.preferredVariant"
                        )
                    }
                }
                if phase == .background {
                    UserDefaults.standard.set(false, forKey: "officeflow.launchCrashed")
                    UserDefaults.standard.set(0, forKey: "officeflow.crashStreak")
                    // Beim Verlassen der App den Widget-Schnappschuss
                    // aktualisieren, damit das Widget aktuelle Daten zeigt.
                    DueWidgetSnapshot.refresh(documents: documents)
                    // Wöchentliche Fälligkeits-Zusammenfassung neu planen,
                    // damit die Zahl beim nächsten Montag aktuell ist.
                    Task {
                        await WeeklyDueSummaryManager.refresh(documents: documents)
                    }
                }
            }
            .task {
                // Abgelaufene Papierkorb-Einträge (älter als 30 Tage) entfernen.
                TrashBin.purgeExpired(in: modelContext)
                // Geplante Erinnerungen mit dem Datenbestand abgleichen.
                await ReminderManager.syncAll(documents)
                // Schnappschuss für das Startbildschirm-Widget aktualisieren.
                DueWidgetSnapshot.refresh(documents: documents)
                // Wöchentliche Fälligkeits-Zusammenfassung neu planen.
                await WeeklyDueSummaryManager.refresh(documents: documents)
            }
    }

    // MARK: - Mehrfachauswahl & Export

    private var selectedDocs: [OfficeDocument] {
        filteredDocuments.filter { selectedDocIDs.contains($0.persistentModelID) }
    }

    private func toggleSelection(_ doc: OfficeDocument) {
        let id = doc.persistentModelID
        if selectedDocIDs.contains(id) {
            selectedDocIDs.remove(id)
        } else {
            selectedDocIDs.insert(id)
        }
    }

    private func exitSelectionMode() {
        isSelectionMode = false
        selectedDocIDs.removeAll()
    }

    /// Backup aller Dokumente als ZIP-Datei: erzeugt pro Dokument einen
    /// Ordner mit PDF-Export und Anhängen plus CSV-Übersicht und öffnet
    /// das Teilen-Menü. Der Fortschritts-Hinweis erscheint, bevor die
    /// (kurz blockierende) Erzeugung beginnt.
    private func makeBackup() {
        let docs = documents
        guard !docs.isEmpty, !isBackingUp else { return }
        withAnimation(.snappy) { isBackingUp = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            let url = DocumentBackupBuilder.makeBackupZIP(for: docs)
            withAnimation(.snappy) { isBackingUp = false }
            if let url {
                shareItem = ShareItem(url: url)
            }
        }
    }

    private func exportSelection() {
        let docs = selectedDocs
        guard !docs.isEmpty else { return }
        if let url = DocumentPDFComposer.makePDF(for: docs) {
            shareItem = ShareItem(url: url)
        }
    }

    /// Auswahl als ein PDF drucken (AirPrint-Dialog).
    private func printSelection() {
        let docs = selectedDocs
        guard !docs.isEmpty else { return }
        if let url = DocumentPDFComposer.makePDF(for: docs) {
            DocumentPrinter.present(url: url, jobName: "Mintfile-Export")
        }
    }

    private func selectionIndicator(isSelected: Bool) -> some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 26))
            .foregroundStyle(isSelected ? Color.accentColor : Color(.tertiaryLabel))
    }

    private var selectionBar: some View {
        HStack(spacing: 12) {
            Button("Fertig") {
                exitSelectionMode()
            }
            .font(.subheadline.weight(.semibold))

            Spacer()

            Text("\(selectedDocs.count) ausgewählt")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()

            Spacer()

            Button {
                printSelection()
            } label: {
                Label("Drucken", systemImage: "printer")
                    .font(.subheadline.weight(.semibold))
            }
            .disabled(selectedDocs.isEmpty)

            Button {
                exportSelection()
            } label: {
                Label("Exportieren", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
            }
            .disabled(selectedDocs.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: - Start-Diagnose

    private func stepText(_ step: String) -> String {
        switch step {
        case "start": "gleich beim App-Start"
        case "schema": "beim Aufbau der Datenstruktur"
        case "container": "beim Laden der Datenbank"
        case "ui": "im Startbildschirm"
        case "stable": "erst kurz nach dem Öffnen"
        default: "an unbekannter Stelle"
        }
    }

    private func crashBanner(_ step: String) -> some View {
        let variant = UserDefaults.standard.integer(forKey: "officeflow.schemaVariant")
        return HStack(spacing: 10) {
            Image(systemName: "stethoscope")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Diagnose: Der letzte Start endete \(stepText(step)).")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                if variant >= 1, variant < 3 {
                    Text("Notbetrieb: Die Datenbank wird neu aufgebaut, gespeicherte Dokumente werden gerade nicht angezeigt.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                crashStep = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.orange.opacity(0.12))
        )
    }

    // MARK: - Summary

    private var summaryCard: some View {
        HStack(spacing: 0) {
            summaryStat(value: documents.count,
                        label: "Gesamt",
                        icon: "tray.full.fill",
                        color: .accentColor)
            Divider().frame(height: 20)
            summaryStat(value: documents.filter { $0.status == .inBearbeitung }.count,
                        label: "In Bearbeitung",
                        icon: "pencil.circle.fill",
                        color: .orange)
            Divider().frame(height: 20)
            summaryStat(value: dueSoonCount,
                        label: "Fällig",
                        icon: "clock.badge.exclamationmark.fill",
                        color: .red)
        }
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func summaryStat(value: Int, label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
            Text("\(value)")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Schnell-Scan

    /// Großer, gut erreichbarer Button unter der Übersicht: öffnet direkt
    /// die Dokumentenscan-Kamera, ohne Umwege über das Anlege-Formular.
    private var quickScanButton: some View {
        Button {
            showingQuickScan = true
        } label: {
            Label("Schnell-Scan", systemImage: "doc.viewfinder.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.borderedProminent)
    }

    // MARK: - Favoriten

    private var favoriteDocuments: [OfficeDocument] {
        documents.filter { $0.isFavorite }
    }

    /// Schnellzugriff-Karte unter der Übersicht: alle als Favorit
    /// markierten Dokumente, antippbar zum Öffnen, Stern-Symbol zum
    /// Wieder-Entfernen.
    private var favoritesCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "star.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.yellow)
                Text("Favoriten")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(favoriteDocuments.count)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.yellow.opacity(0.16)))
                    .foregroundStyle(.orange)
            }
            .padding(.bottom, 6)

            ForEach(favoriteDocuments) { doc in
                favoriteRow(doc)
                if doc != favoriteDocuments.last {
                    Divider()
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func favoriteRow(_ doc: OfficeDocument) -> some View {
        NavigationLink(value: doc) {
            HStack(spacing: 12) {
                Image(systemName: "star.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.yellow)
                    .frame(width: 26)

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

                Button {
                    removeFavorite(doc)
                } label: {
                    Image(systemName: "star.slash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func removeFavorite(_ doc: OfficeDocument) {
        withAnimation(.snappy) { doc.isFavorite = false }
        try? modelContext.save()
    }

    /// Kontextmenü-Eintrag der Dokumentliste: Favorit setzen oder entfernen.
    private func favoriteContextMenuItem(_ doc: OfficeDocument) -> some View {
        Button {
            withAnimation(.snappy) { doc.isFavorite.toggle() }
            try? modelContext.save()
        } label: {
            Label(doc.isFavorite ? "Favorit entfernen" : "Als Favorit markieren",
                  systemImage: doc.isFavorite ? "star.slash" : "star")
        }
    }

    /// Kontextmenü-Eintrag der Dokumentliste: Kopie anlegen und direkt öffnen.
    private func duplicateContextMenuItem(_ doc: OfficeDocument) -> some View {
        Button {
            duplicatedDocument = DocumentDuplicator.duplicate(doc, in: modelContext)
        } label: {
            Label("Duplizieren", systemImage: "doc.on.doc")
        }
    }

    // MARK: - Fälligkeiten

    private var dueDocuments: [OfficeDocument] {
        documents
            .filter { doc in
                guard doc.dueDate != nil else { return false }
                return doc.status != .archiviert && doc.status != .genehmigt
            }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var visibleDueDocuments: [OfficeDocument] {
        showAllDue ? dueDocuments : Array(dueDocuments.prefix(3))
    }

    private var dueSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.exclamationmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                Text("Fälligkeiten")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(dueDocuments.count)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.red.opacity(0.12)))
                    .foregroundStyle(.red)
                NavigationLink {
                    DueCalendarView()
                } label: {
                    Image(systemName: "calendar")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 28, height: 28)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }
            }
            .padding(.bottom, 6)

            ForEach(visibleDueDocuments) { doc in
                dueRow(doc)
                if doc != visibleDueDocuments.last {
                    Divider()
                }
            }

            if dueDocuments.count > 3 {
                Button {
                    withAnimation(.snappy) { showAllDue.toggle() }
                } label: {
                    Label(showAllDue ? "Weniger anzeigen"
                                     : "Alle \(dueDocuments.count) anzeigen",
                          systemImage: showAllDue ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func dueRow(_ doc: OfficeDocument) -> some View {
        let overdue = isOverdue(doc)
        return NavigationLink(value: doc) {
            HStack(spacing: 12) {
                Image(systemName: overdue ? "exclamationmark.circle.fill" : "calendar")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(overdue ? Color.red : Color.orange)
                    .frame(width: 26)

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

                VStack(alignment: .trailing, spacing: 2) {
                    Text(dueLabel(doc))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(overdue ? Color.red : Color.secondary)
                    if overdue {
                        Text("Überfällig")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.red.opacity(0.12)))
                            .foregroundStyle(.red)
                    }
                }
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func isOverdue(_ doc: OfficeDocument) -> Bool {
        guard let due = doc.dueDate else { return false }
        return due < Calendar.current.startOfDay(for: Date())
    }

    private func dueLabel(_ doc: OfficeDocument) -> String {
        guard let due = doc.dueDate else { return "" }
        let cal = Calendar.current
        if due < cal.startOfDay(for: Date()) {
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: due), to: cal.startOfDay(for: Date())).day ?? 0
            return days == 1 ? "Seit gestern" : "Seit \(days) Tagen"
        }
        if cal.isDateInToday(due) { return "Heute" }
        if cal.isDateInTomorrow(due) { return "Morgen" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateFormat = "d. MMM yyyy"
        return formatter.string(from: due)
    }

    // MARK: - Filters

    private var filterBars: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                statusChip(nil, label: "Alle", icon: "square.grid.2x2")
                ForEach(DocStatus.allCases) { s in
                    statusChip(s, label: s.rawValue, icon: s.icon)
                }

                Rectangle()
                    .fill(Color(.separator))
                    .frame(width: 1, height: 18)
                    .padding(.horizontal, 2)

                ForEach(allCategories, id: \.self) { c in
                    categoryChip(c)
                }

                if !availableTags.isEmpty {
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 2)

                    ForEach(availableTags, id: \.self) { tag in
                        tagChip(tag)
                    }
                }

                if !availableLocations.isEmpty {
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(width: 1, height: 18)
                        .padding(.horizontal, 2)

                    ForEach(availableLocations, id: \.self) { location in
                        locationChip(location)
                    }
                }
            }
        }
    }

    private func statusChip(_ status: DocStatus?, label: String, icon: String) -> some View {
        let isSelected = selectedStatus == status
        return Button {
            withAnimation(.snappy) { selectedStatus = status }
        } label: {
            Label(label, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func categoryChip(_ category: DocCategory) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            withAnimation(.snappy) { selectedCategory = isSelected ? nil : category }
        } label: {
            Label(category.name, systemImage: category.icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isSelected ? category.color : Color(.secondarySystemGroupedBackground))
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    /// Chip eines Schlagworts in der Filterleiste: ein Tipp wählt es aus,
    /// ein weiterer hebt die Auswahl wieder auf.
    private func tagChip(_ tag: String) -> some View {
        let isSelected = selectedTag?.caseInsensitiveCompare(tag) == .orderedSame
        return Button {
            withAnimation(.snappy) { selectedTag = isSelected ? nil : tag }
        } label: {
            Label(tag, systemImage: "tag")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    /// Chip eines Ablageorts in der Filterleiste: ein Tipp wählt ihn aus,
    /// ein weiterer hebt die Auswahl wieder auf.
    private func locationChip(_ location: String) -> some View {
        let isSelected = selectedLocation?.caseInsensitiveCompare(location) == .orderedSame
        return Button {
            withAnimation(.snappy) { selectedLocation = isSelected ? nil : location }
        } label: {
            Label(location, systemImage: "archivebox")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                )
                .foregroundStyle(isSelected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Kompakte Dokumentzeile

    /// Untertitel der Zeile: Aktenzeichen (sofern vorhanden) · Kategorie ·
    /// Ablageort (sofern vorhanden) · Datum.
    private func rowSubtitle(_ doc: OfficeDocument) -> String {
        var parts: [String] = []
        if !doc.fileNumber.isEmpty {
            parts.append("AZ \(doc.fileNumber)")
        }
        parts.append(doc.category.name)
        let location = doc.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        if !location.isEmpty {
            parts.append("Ort: \(location)")
        }
        parts.append(doc.updatedAt.formatted(date: .numeric, time: .omitted))
        return parts.joined(separator: " · ")
    }

    /// Schlanke Zeile für die Übersicht: Symbol, Titel, Kategorie · Datum und
    /// Status in einer Zeile – weniger Details, mehr Dokumente im Blick.
    private func compactDocumentRow(_ doc: OfficeDocument) -> some View {
        HStack(spacing: 10) {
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
                // Aktenzeichen (sofern vorhanden) · Kategorie · Datum
                Text(rowSubtitle(doc))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if let due = doc.dueDate, doc.status != .archiviert, doc.isOverdue {
                Image(systemName: "clock.badge.exclamationmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.red)
            }

            Text(doc.status.rawValue)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(doc.status.color)
                .lineLimit(1)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: documents.isEmpty ? "tray" : "magnifyingglass")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
            Text(documents.isEmpty ? "Noch keine Dokumente" : "Keine Treffer")
                .font(.headline)
            Text(documents.isEmpty
                 ? "Lege dein erstes Dokument an und bring Ordnung in die Büroablage."
                 : "Passe Suche oder Filter an.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if documents.isEmpty {
                Button {
                    showingAdd = true
                } label: {
                    Label("Dokument anlegen", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Seed data

    private func seedIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: "officeflow.didSeed") else { return }
        defaults.set(true, forKey: "officeflow.didSeed")

        let cal = Calendar.current
        let now = Date()

        let samples: [(String, String, Category, DocStatus, [String], Date?, Int)] = [
            ("Mietvertrag Bürogeschoss 3",
             "Mietvertrag mit der Immobilien Nord AG über 12 Jahre. Kündigungsfrist: 6 Monate zum Quartalsende. Nächste Anpassung der Betriebskosten im Januar.",
             .vertraege, .genehmigt, ["miete", "langfristig"],
             cal.date(byAdding: .day, value: 120, to: now), -42),
            ("Rechnung IT-Dienstleister Q3",
             "Wartung der Serverinfrastruktur, 1.850 € netto. Zahlungsziel 14 Tage, per Lastschrift eingereicht.",
             .rechnungen, .inBearbeitung, ["it", "quartal"],
             cal.date(byAdding: .day, value: 5, to: now), -3),
            ("Protokoll Teambesprechung KW 36",
             "Themen: Umstellung auf neues Zeiterfassungstool, Urlaubsplanung Herbst, Zuständigkeiten für die Kundenumfrage.",
             .protokolle, .neu, ["team", "kw36"],
             nil, -1),
            ("Quartalsbericht Marketing",
             "Kampagnenperformance über Ziel: +18 % Reichweite, Kosten pro Lead gesenkt. Empfehlung: Budget für Social-Media-Anzeigen im Q4 erhöhen.",
             .berichte, .inBearbeitung, ["marketing", "q3"],
             cal.date(byAdding: .day, value: 12, to: now), -8),
            ("Arbeitsmittel-Richtlinie",
             "Regelung zur Ausgabe und Rückgabe von Arbeitsmitteln. Überarbeitung nach neuer Rechtslage geplant.",
             .sonstiges, .archiviert, ["personal", "richtlinie"],
             nil, -90)
        ]

        // Fortlaufende Aktenzeichen je Jahr, damit auch die Beispieldokumente
        // wie angelegte Dokumente nummeriert sind.
        var numbersPerYear: [Int: Int] = [:]

        for (title, content, category, status, tags, due, ageDays) in samples {
            let created = cal.date(byAdding: .day, value: ageDays, to: now) ?? now
            let doc = OfficeDocument(
                title: title,
                documentContent: content,
                categoryRaw: category.rawValue,
                statusRaw: status.rawValue,
                tags: tags,
                dueDate: due,
                createdAt: created,
                updatedAt: created
            )
            let year = cal.component(.year, from: created)
            numbersPerYear[year, default: 0] += 1
            doc.fileNumber = String(format: "%d-%03d", year, numbersPerYear[year]!)
            modelContext.insert(doc)
        }
        try? modelContext.save()
    }
}

#Preview {
    ContentView()
        .modelContainer(for: OfficeDocument.self, inMemory: true)
}



// MARK: - Sortierung

/// Wählbare Reihenfolge der Dokumentliste. Die Auswahl bleibt bis zum
/// App-Neustart erhalten und gilt für die Liste wie für die Auswahl-Ansicht.
enum DocumentSortOrder: String, CaseIterable, Identifiable {
    case newest = "Neueste zuerst"
    case oldest = "Älteste zuerst"
    case titleAZ = "Titel A–Z"
    case dueDate = "Fälligkeit"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newest: "Neueste zuerst"
        case .oldest: "Älteste zuerst"
        case .titleAZ: "Titel A–Z"
        case .dueDate: "Fälligkeit"
        }
    }

    var icon: String {
        switch self {
        case .newest: "arrow.down"
        case .oldest: "arrow.up"
        case .titleAZ: "textformat.abc"
        case .dueDate: "calendar"
        }
    }

    private static let storageKey = "officeflow.sortOrder"

    /// Zuletzt gewählte Sortierung – beim App-Start wiederhergestellt.
    static var stored: DocumentSortOrder {
        DocumentSortOrder(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .newest
    }

    static func save(_ order: DocumentSortOrder) {
        UserDefaults.standard.set(order.rawValue, forKey: storageKey)
    }

    /// Ordnet die übergebene (bereits gefilterte) Dokumentliste neu.
    func sort(_ docs: [OfficeDocument]) -> [OfficeDocument] {
        switch self {
        case .newest:
            docs.sorted { $0.updatedAt > $1.updatedAt }
        case .oldest:
            docs.sorted { $0.updatedAt < $1.updatedAt }
        case .titleAZ:
            docs.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .dueDate:
            docs.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        }
    }
}

// MARK: - Notmodus

/// Not-Bildschirm, der nur erscheint, wenn die App mehrmals hintereinander
/// beim Start abgestürzt ist. Er zeigt die Diagnose an und ermöglicht einen
/// kontrollierten Neustart-Versuch.
struct EmergencyView: View {
    @State private var lastStep: String = UserDefaults.standard.string(forKey: "officeflow.crashStep") ?? "start"
    @State private var variant: Int = UserDefaults.standard.integer(forKey: "officeflow.schemaVariant")
    @State private var resetDone = false

    private var stepText: String {
        switch lastStep {
        case "start": "gleich beim App-Start"
        case "schema": "beim Aufbau der Datenstruktur"
        case "container": "beim Laden der Datenbank"
        case "ui": "im Startbildschirm"
        case "stable": "erst kurz nach dem Öffnen"
        default: "an unbekannter Stelle"
        }
    }

    private var variantText: String {
        switch variant {
        case 1: "Datenstruktur ohne Vorlagen-Modul"
        case 2: "Datenstruktur ohne Vorlagen- und Briefe-Modul"
        default: "minimale Datenstruktur"
        }
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "lifepreserver")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(.orange)

            Text("Notmodus")
                .font(.title.weight(.bold))

            Text("Mintfile konnte mehrmals hintereinander nicht starten. Damit du die App wenigstens öffnen kannst, läuft sie gerade ohne deine gespeicherten Daten.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            VStack(alignment: .leading, spacing: 8) {
                Label("Diagnose", systemImage: "stethoscope")
                    .font(.subheadline.weight(.semibold))
                Text("Der letzte Start endete \(stepText).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Aktive Sicherheitsstufe: \(variantText).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.orange.opacity(0.12))
            )
            .padding(.horizontal, 24)

            if resetDone {
                Text("Zurückgesetzt. Bitte schließe die App jetzt vollständig und öffne sie erneut.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            } else {
                Button {
                    let d = UserDefaults.standard
                    d.set(0, forKey: "officeflow.crashStreak")
                    d.set(false, forKey: "officeflow.launchCrashed")
                    d.set(true, forKey: "officeflow.cloudKitDisabled")
                    d.set("start", forKey: "officeflow.launchStep")
                    resetDone = true
                } label: {
                    Label("Erneut versuchen", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }
}

// MARK: - Prüfversion

/// Unabhängiger Testbildschirm der Prüfversion: zeigt, ob das Programm
/// überhaupt läuft, und versucht die Datenbank-Erstellung in vier Stufen.
/// Schlägt eine Stufe fehl (App schließt sich), steht im Protokoll des
/// nächsten Starts, welcher Test zuletzt versucht wurde.
struct DiagnosticLaunchView: View {
    @State private var log: [String] = UserDefaults.standard.stringArray(forKey: "officeflow.launchLog") ?? []
    @State private var results: [String: String] = [:]
    @State private var iosVersion = ""
    @State private var freeDisk = ""
    @State private var fileWrite = "wird geprüft …"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("Prüfversion A3", systemImage: "waveform.path.ecg")
                    .font(.headline)

                Text("Wenn du diesen Bildschirm siehst, läuft das Programm selbst. Tippe die Tests der Reihe nach an. Schließt sich die App bei einem Test, weiß das Protokoll beim nächsten Start, welcher Test es war.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 6) {
                    Label("Gerät", systemImage: "iphone.gen3")
                        .font(.subheadline.weight(.semibold))
                    Text("iOS: \(iosVersion.isEmpty ? "…" : iosVersion)")
                        .font(.caption2.monospaced())
                    Text("Freier Speicher: \(freeDisk.isEmpty ? "…" : freeDisk)")
                        .font(.caption2.monospaced())
                    Text("Datei-Test: \(fileWrite)")
                        .font(.caption2.monospaced())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemGroupedBackground)))

                testButton("1 · Datenbank minimal (nur im Speicher)") {
                    let schema = Schema([OfficeDocument.self])
                    _ = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
                }

                testButton("2 · Datenbank vollständig (nur im Speicher)") {
                    let schema = Schema([
                        OfficeDocument.self,
                        DocumentAttachment.self,
                        DocumentCategory.self,
                        Letter.self,
                        LetterContact.self,
                        DocumentTemplate.self
                    ])
                    _ = try ModelContainer(for: schema, configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
                }

                testButton("3 · Datenbank vollständig mit Test-Datei") {
                    let schema = Schema([
                        OfficeDocument.self,
                        DocumentAttachment.self,
                        DocumentCategory.self,
                        Letter.self,
                        LetterContact.self,
                        DocumentTemplate.self
                    ])
                    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    let url = dir.appendingPathComponent("officeflow-diag.store")
                    _ = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
                }

                testButton("4 · Echte Standard-Datenbankdatei") {
                    let schema = Schema([
                        OfficeDocument.self,
                        DocumentAttachment.self,
                        DocumentCategory.self,
                        Letter.self,
                        LetterContact.self,
                        DocumentTemplate.self
                    ])
                    _ = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema)])
                }

                if !results.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(results.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                            Text(value)
                                .font(.caption)
                                .foregroundStyle(value.contains("erfolgreich") ? Color.green : Color.red)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Protokoll")
                        .font(.subheadline.weight(.semibold))
                    if log.isEmpty {
                        Text("Noch keine Einträge.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(log.reversed().prefix(20).enumerated()), id: \.offset) { _, entry in
                            Text(entry)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("Protokoll löschen") {
                        UserDefaults.standard.set([String](), forKey: "officeflow.launchLog")
                        log = []
                        results = [:]
                    }
                    .font(.caption)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemGroupedBackground)))
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .task { gatherDeviceInfo() }
    }

    private func testButton(_ title: String, _ attempt: @escaping () throws -> Void) -> some View {
        Button {
            OfficeFlowApp.appendLog("Test gestartet: \(title)")
            log = UserDefaults.standard.stringArray(forKey: "officeflow.launchLog") ?? []
            do {
                try attempt()
                results[title] = "\(title) → erfolgreich"
                OfficeFlowApp.appendLog("Test erfolgreich: \(title)")
                log = UserDefaults.standard.stringArray(forKey: "officeflow.launchLog") ?? []
            } catch {
                // Vollständige Fehlerdarstellung statt Kurzform: zeigt die
                // eigentliche SwiftData-Fehlerart samt zugrundeliegender Ursache.
                let detail = String(describing: error)
                results[title] = "\(title) → Fehler: \(detail)"
                OfficeFlowApp.appendLog("Test fehlgeschlagen: \(title) – \(detail)")
                log = UserDefaults.standard.stringArray(forKey: "officeflow.launchLog") ?? []
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .tint(.accentColor)
    }

    private func gatherDeviceInfo() {
        iosVersion = ProcessInfo.processInfo.operatingSystemVersionString

        if let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let bytes = values.volumeAvailableCapacityForImportantUsage {
            freeDisk = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        } else {
            freeDisk = "nicht ermittelbar"
        }

        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("officeflow-diag-write.txt")
        do {
            try Data("mintfile".utf8).write(to: url)
            try? FileManager.default.removeItem(at: url)
            fileWrite = "erfolgreich ✓"
        } catch {
            fileWrite = "fehlgeschlagen – \(String(describing: error))"
        }
    }
}
