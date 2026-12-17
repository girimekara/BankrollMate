import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var languageSettings: LanguageSettings
    @State private var showingPaywall = false
    @State private var showingImporter = false
    @State private var importMessage: String?
    @State private var exportURL: URL?
    @State private var newBankrollName = ""
    @State private var newLocationName = ""
    @State private var renameTarget: Bankroll?
    @State private var renameText = ""
    @State private var deleteTarget: Bankroll?

    var body: some View {
        NavigationStack {
            List {
                languageSection
                currencySection
                bankrollSection
                locationSection
                dataSection
                proSection
                aboutSection
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
            .fileImporter(isPresented: $showingImporter,
                          allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                handleImport(result)
            }
            .alert("Rename bankroll", isPresented: renamePresented) {
                TextField("Name", text: $renameText)
                Button("Save") {
                    if let target = renameTarget {
                        data.renameBankroll(id: target.id, name: renameText)
                    }
                    renameTarget = nil
                }
                Button("Cancel", role: .cancel) { renameTarget = nil }
            }
            .confirmationDialog("Delete this bankroll and all its sessions?",
                                isPresented: deletePresented,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let target = deleteTarget {
                        data.deleteBankroll(id: target.id)
                    }
                    deleteTarget = nil
                }
                Button("Cancel", role: .cancel) { deleteTarget = nil }
            } message: {
                Text("Export a CSV first if you want to keep these records.")
            }
            .onAppear { regenerateExport() }
            .onChange(of: data.sessions) { _, _ in regenerateExport() }
            .onChange(of: data.currency) { _, _ in regenerateExport() }
        }
    }

    private var renamePresented: Binding<Bool> {
        Binding(get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } })
    }

    private var deletePresented: Binding<Bool> {
        Binding(get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } })
    }

    private var languageSection: some View {
        Section {
            Picker("Language", selection: $languageSettings.language) {
                ForEach(AppLanguage.allCases) { language in
                    Text(verbatim: language.displayName).tag(language)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Language")
        }
    }

    private var currencySection: some View {
        Section {
            Picker("Currency", selection: $data.currency) {
                ForEach(CurrencyOption.allCases) { currency in
                    Text(verbatim: currency.rawValue).tag(currency)
                }
            }
        } header: {
            Text("Currency")
        } footer: {
            Text("Changing currency only changes the label. Amounts are not converted.")
        }
    }

    @MainActor
    private var bankrollSection: some View {
        Section {
            ForEach(data.bankrolls) { bankroll in
                HStack {
                    Button {
                        data.currentBankrollID = bankroll.id
                    } label: {
                        HStack {
                            Text(verbatim: bankroll.name)
                                .foregroundStyle(Color.primary)
                            if data.currentBankroll?.id == bankroll.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    Spacer()
                    Button("Rename") {
                        renameText = bankroll.name
                        renameTarget = bankroll
                    }
                    .font(.footnote)
                    if data.bankrolls.count > 1 {
                        Button("Delete", role: .destructive) {
                            deleteTarget = bankroll
                        }
                        .font(.footnote)
                    }
                }
            }
            HStack {
                TextField("New bankroll name", text: $newBankrollName)
                Button("Add") {
                    if data.bankrolls.count >= 1
                        && !UnlockLimits.canUseMultipleBankrolls(isPro: store.isPro) {
                        showingPaywall = true
                    } else {
                        data.addBankroll(name: newBankrollName)
                        newBankrollName = ""
                    }
                }
                .disabled(newBankrollName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Bankrolls")
        } footer: {
            Text("One bankroll is free. Multiple bankrolls are a Pro feature.")
        }
    }

    @MainActor
    private var locationSection: some View {
        Section {
            ForEach(data.savedLocations, id: \.self) { location in
                Text(verbatim: location)
            }
            .onDelete { offsets in
                for index in offsets {
                    data.deleteLocation(data.savedLocations[index])
                }
            }
            HStack {
                TextField("New location", text: $newLocationName)
                Button("Add") {
                    data.addLocation(newLocationName)
                    newLocationName = ""
                }
                .disabled(newLocationName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Saved locations")
        }
    }

    @MainActor
    private var dataSection: some View {
        Section {
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Export CSV (free)", systemImage: "square.and.arrow.up")
                }
            }
            Button {
                showingImporter = true
            } label: {
                Label("Import CSV", systemImage: "square.and.arrow.down")
            }
            if let importMessage {
                Text(verbatim: importMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Your data")
        } footer: {
            Text("Export is always free. Your records live on this device and are never locked behind a server or a paywall.")
        }
    }

    private var proSection: some View {
        Section {
            if store.isPro {
                Label("Pro unlocked. Thank you!", systemImage: "checkmark.seal.fill")
            } else {
                Button("See Pro") { showingPaywall = true }
                Button("Restore Purchase") {
                    Task { await store.restorePurchases() }
                }
            }
        } header: {
            Text("Pro")
        }
    }

    private var aboutSection: some View {
        Section {
            Text("BankrollMate is a record-keeping tool only. It does not offer real-money play, odds, or strategy advice, and it is not financial or tax advice.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Text("Fully offline. No account. Records are stored on this device and saved automatically after every change.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("About")
        }
    }

    @MainActor
    private func regenerateExport() {
        let csv = CSVService.export(sessions: data.sessions,
                                    bankrolls: data.bankrolls,
                                    currency: data.currency)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("bankrollmate-sessions.csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        exportURL = url
    }

    @MainActor
    private func handleImport(_ result: Result<URL, Error>) {
        let language = languageSettings.language
        guard let bankroll = data.currentBankroll else { return }
        switch result {
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                importMessage = language.string("Could not read that file.")
                return
            }
            let parsed = CSVService.parseImport(text, bankrollID: bankroll.id,
                                                currency: data.currency)
            let added = data.importSessions(parsed.sessions)
            let format = language.string("Imported %lld sessions. Skipped %lld rows.")
            importMessage = String(format: format, added, parsed.skippedRows)
            regenerateExport()
        case .failure:
            importMessage = language.string("Could not read that file.")
        }
    }
}
