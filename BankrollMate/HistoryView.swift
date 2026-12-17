import SwiftUI

enum ResultFilter: String, CaseIterable, Identifiable {
    case all
    case wins
    case losses

    var id: String { rawValue }
}

struct HistoryView: View {
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var languageSettings: LanguageSettings
    @State private var searchText = ""
    @State private var gameFilter: GameType?
    @State private var locationFilter: String?
    @State private var resultFilter: ResultFilter = .all
    @State private var showingAdd = false
    @State private var showingPaywall = false

    var body: some View {
        NavigationStack {
            Group {
                if filteredSessions.isEmpty {
                    ContentUnavailableView {
                        Label("No sessions", systemImage: "list.bullet.rectangle")
                    } description: {
                        Text("Sessions you log will appear here. Search and filters only narrow this list; nothing is hidden from export.")
                    }
                } else {
                    List {
                        ForEach(filteredSessions) { session in
                            NavigationLink {
                                SessionDetailView(sessionID: session.id)
                            } label: {
                                sessionRow(session)
                            }
                        }
                        .onDelete { offsets in
                            let ids = offsets.map { filteredSessions[$0].id }
                            data.deleteSessions(ids: ids)
                        }
                    }
                }
            }
            .navigationTitle("History")
            .searchable(text: $searchText, prompt: Text("Search notes, location, stakes…"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("Add session"))
                }
                ToolbarItem(placement: .topBarLeading) {
                    filterMenu
                }
            }
            .sheet(isPresented: $showingAdd) {
                SessionEditView(existing: nil)
            }
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
        }
    }

    @MainActor
    private var filteredSessions: [SessionRecord] {
        var result = data.currentSessions
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        if !query.isEmpty {
            result = result.filter { session in
                session.notes.lowercased().contains(query)
                    || session.location.lowercased().contains(query)
                    || session.stakes.lowercased().contains(query)
                    || session.gameDisplayName.lowercased().contains(query)
            }
        }
        if store.isPro {
            if let gameFilter {
                result = result.filter { $0.gameType == gameFilter }
            }
            if let locationFilter {
                result = result.filter { $0.location == locationFilter }
            }
            if resultFilter == .wins {
                result = result.filter { $0.profitMinor > 0 }
            } else if resultFilter == .losses {
                result = result.filter { $0.profitMinor < 0 }
            }
        }
        return result
    }

    @ViewBuilder
    private var filterMenu: some View {
        if UnlockLimits.canUseAdvancedFilters(isPro: store.isPro) {
            Menu {
                Picker("Game", selection: $gameFilter) {
                    Text("All games").tag(GameType?.none)
                    Text(verbatim: "NLH").tag(GameType?.some(.nlh))
                    Text(verbatim: "PLO").tag(GameType?.some(.plo))
                    Text(verbatim: "Limit").tag(GameType?.some(.limit))
                    Text("Other").tag(GameType?.some(.other))
                }
                Picker("Location", selection: $locationFilter) {
                    Text("All locations").tag(String?.none)
                    ForEach(data.allLocations, id: \.self) { location in
                        Text(verbatim: location).tag(String?.some(location))
                    }
                }
                Picker("Result", selection: $resultFilter) {
                    Text("All results").tag(ResultFilter.all)
                    Text("Wins only").tag(ResultFilter.wins)
                    Text("Losses only").tag(ResultFilter.losses)
                }
                Button("Clear filters") {
                    gameFilter = nil
                    locationFilter = nil
                    resultFilter = .all
                }
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel(Text("Filters"))
        } else {
            Button {
                showingPaywall = true
            } label: {
                Image(systemName: "line.3.horizontal.decrease.circle")
            }
            .accessibilityLabel(Text("Filters"))
        }
    }

    @MainActor
    private func sessionRow(_ session: SessionRecord) -> some View {
        let language = languageSettings.language
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: rowTitle(session))
                    .font(.headline)
                Text(session.startDate, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                ProfitText(minor: session.profitMinor,
                           text: Format.money(session.profitMinor, data: data,
                                              language: language,
                                              showPlus: true))
                    .bold()
                Text(verbatim: Format.durationText(minutes: session.durationMinutes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func rowTitle(_ session: SessionRecord) -> String {
        var parts = [session.gameDisplayName]
        if !session.stakes.isEmpty { parts.append(session.stakes) }
        if !session.location.isEmpty { parts.append(session.location) }
        if session.isTournament { parts.append("T") }
        return parts.joined(separator: " · ")
    }
}
