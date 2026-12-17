import SwiftUI

/// Card shown on the dashboard while a session is in progress.
/// The live session is persisted on every change, so it survives
/// the app being killed mid-session.
struct LiveCardView: View {
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var languageSettings: LanguageSettings
    @State private var showingRebuy = false
    @State private var showingFinish = false
    @State private var showingDiscardConfirm = false

    var body: some View {
        if let live = data.liveSession {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Live session", systemImage: "timer")
                        .font(.headline)
                    Spacer()
                    TimelineView(.periodic(from: Date(), by: 1)) { context in
                        Text(verbatim: Format.elapsedText(
                            seconds: live.elapsedSeconds(now: context.date)))
                            .font(.title3.monospacedDigit().bold())
                    }
                }
                Text(verbatim: liveSummary(live))
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    if live.isRunning {
                        Button("Pause") { data.pauseLiveSession() }
                            .buttonStyle(.bordered)
                    } else {
                        Button("Resume") { data.resumeLiveSession() }
                            .buttonStyle(.borderedProminent)
                    }
                    Button("Add rebuy") { showingRebuy = true }
                        .buttonStyle(.bordered)
                    Button("Finish") { showingFinish = true }
                        .buttonStyle(.borderedProminent)
                }
                Button("Discard live session", role: .destructive) {
                    showingDiscardConfirm = true
                }
                .font(.footnote)
            }
            .padding()
            .background(Color.green.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .sheet(isPresented: $showingRebuy) {
                AmountEntryView(titleKey: "Add rebuy") { minor in
                    data.addLiveRebuy(minor: minor)
                }
            }
            .sheet(isPresented: $showingFinish) {
                LiveFinishView(live: live)
            }
            .confirmationDialog("Discard live session?",
                                isPresented: $showingDiscardConfirm,
                                titleVisibility: .visible) {
                Button("Discard", role: .destructive) {
                    data.discardLiveSession()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    @MainActor
    private func liveSummary(_ live: LiveSession) -> String {
        let language = languageSettings.language
        var parts: [String] = []
        parts.append(live.gameType == .other && !live.customGame.isEmpty
                     ? live.customGame : live.gameType.rawValue)
        if !live.stakes.isEmpty { parts.append(live.stakes) }
        if !live.location.isEmpty { parts.append(live.location) }
        let invested = live.buyInMinor + live.rebuyMinor
        parts.append(Format.money(invested, data: data, language: language))
        return parts.joined(separator: " · ")
    }
}

/// Simple amount entry sheet (rebuy etc.).
struct AmountEntryView: View {
    var titleKey: String
    var onSave: (Int64) -> Void

    @EnvironmentObject private var data: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Amount", text: $amountText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle(Text(LocalizedStringKey(titleKey)))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let minor = Money.parse(amountText,
                                                   currency: data.currency) {
                            onSave(minor)
                        }
                        dismiss()
                    }
                    .disabled(Money.parse(amountText,
                                          currency: data.currency) == nil)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Finish sheet: cash-out (or prize), finishing place, notes.
struct LiveFinishView: View {
    var live: LiveSession

    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var languageSettings: LanguageSettings
    @Environment(\.dismiss) private var dismiss
    @State private var cashOutText = ""
    @State private var placeText = ""
    @State private var notes: String

    init(live: LiveSession) {
        self.live = live
        _notes = State(initialValue: live.notes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if live.isTournament {
                        TextField("Prize", text: $cashOutText)
                            .keyboardType(.decimalPad)
                        TextField("Finishing place", text: $placeText)
                            .keyboardType(.numberPad)
                    } else {
                        TextField("Cash-out", text: $cashOutText)
                            .keyboardType(.decimalPad)
                    }
                } header: {
                    Text("Result")
                } footer: {
                    Text("Leave empty for zero (for example, busting out).")
                }
                Section {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                } header: {
                    Text("Notes")
                }
            }
            .navigationTitle("Finish session")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cashOut = Money.parse(cashOutText,
                                                  currency: data.currency) ?? 0
                        data.finishLiveSession(
                            cashOutMinor: cashOut,
                            finishingPlace: Int(placeText),
                            notes: notes)
                        dismiss()
                    }
                }
            }
        }
    }
}

/// Start-a-live-session form.
struct LiveStartView: View {
    @EnvironmentObject private var data: DataStore
    @Environment(\.dismiss) private var dismiss
    @State private var gameType: GameType = .nlh
    @State private var customGame = ""
    @State private var stakes = ""
    @State private var location = ""
    @State private var buyInText = ""
    @State private var isTournament = false
    @State private var notes = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Tournament", isOn: $isTournament)
                    Picker("Game", selection: $gameType) {
                        Text(verbatim: "NLH").tag(GameType.nlh)
                        Text(verbatim: "PLO").tag(GameType.plo)
                        Text(verbatim: "Limit").tag(GameType.limit)
                        Text("Other").tag(GameType.other)
                    }
                    if gameType == .other {
                        TextField("Custom game", text: $customGame)
                    }
                    TextField("Stakes (e.g. 1/3)", text: $stakes)
                    LocationField(location: $location)
                    TextField("Buy-in", text: $buyInText)
                        .keyboardType(.decimalPad)
                }
                Section {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                } header: {
                    Text("Notes")
                }
            }
            .navigationTitle("Start live session")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        guard let bankroll = data.currentBankroll else { return }
                        let now = Date()
                        data.startLiveSession(LiveSession(
                            bankrollID: bankroll.id,
                            startedAt: now,
                            accumulatedSeconds: 0,
                            runningSince: now,
                            gameType: gameType,
                            customGame: customGame,
                            stakes: stakes,
                            location: location,
                            buyInMinor: Money.parse(buyInText,
                                                    currency: data.currency) ?? 0,
                            rebuyMinor: 0,
                            isTournament: isTournament,
                            notes: notes))
                        dismiss()
                    }
                }
            }
        }
    }
}

/// Location text field with a menu of saved locations.
struct LocationField: View {
    @Binding var location: String
    @EnvironmentObject private var data: DataStore

    var body: some View {
        HStack {
            TextField("Location", text: $location)
            if !data.allLocations.isEmpty {
                Menu {
                    ForEach(data.allLocations, id: \.self) { saved in
                        Button(saved) { location = saved }
                    }
                } label: {
                    Image(systemName: "chevron.down.circle")
                }
            }
        }
    }
}
