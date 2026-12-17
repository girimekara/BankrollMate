import SwiftUI

/// Add / edit a session. Long notes get a real editor and are
/// shown in full on the detail screen — the original app's notes
/// section was broken and long notes were unreadable.
struct SessionEditView: View {
    var existing: SessionRecord?

    @EnvironmentObject private var data: DataStore
    @Environment(\.dismiss) private var dismiss

    @State private var startDate: Date
    @State private var useEndDate: Bool
    @State private var endDate: Date
    @State private var durationHoursText: String
    @State private var durationMinutesText: String
    @State private var gameType: GameType
    @State private var customGame: String
    @State private var stakes: String
    @State private var location: String
    @State private var buyInText: String
    @State private var rebuyText: String
    @State private var cashOutText: String
    @State private var isTournament: Bool
    @State private var placeText: String
    @State private var notes: String

    init(existing: SessionRecord?) {
        self.existing = existing
        let now = Date()
        _startDate = State(initialValue: existing?.startDate ?? now)
        _useEndDate = State(initialValue: existing?.endDate != nil)
        _endDate = State(initialValue: existing?.endDate ?? now)
        let minutes = existing?.durationMinutes ?? 0
        _durationHoursText = State(initialValue: minutes > 0 ? String(minutes / 60) : "")
        _durationMinutesText = State(initialValue: minutes > 0 ? String(minutes % 60) : "")
        _gameType = State(initialValue: existing?.gameType ?? .nlh)
        _customGame = State(initialValue: existing?.customGame ?? "")
        _stakes = State(initialValue: existing?.stakes ?? "")
        _location = State(initialValue: existing?.location ?? "")
        // Amount fields are filled in onAppear, once the currency
        // from the environment is available.
        _buyInText = State(initialValue: "")
        _rebuyText = State(initialValue: "")
        _cashOutText = State(initialValue: "")
        _isTournament = State(initialValue: existing?.isTournament ?? false)
        _placeText = State(initialValue: existing?.finishingPlace.map { String($0) } ?? "")
        _notes = State(initialValue: existing?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Tournament", isOn: $isTournament)
                    DatePicker("Date", selection: $startDate)
                    Toggle("Set end time", isOn: $useEndDate)
                    if useEndDate {
                        DatePicker("End", selection: $endDate)
                    } else {
                        HStack {
                            Text("Duration")
                            Spacer()
                            TextField("Hours", text: $durationHoursText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 60)
                            Text(verbatim: "h")
                                .foregroundStyle(.secondary)
                            TextField("Minutes", text: $durationMinutesText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 60)
                            Text(verbatim: "m")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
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
                }
                Section {
                    TextField("Buy-in", text: $buyInText)
                        .keyboardType(.decimalPad)
                    TextField("Rebuys (total)", text: $rebuyText)
                        .keyboardType(.decimalPad)
                    if isTournament {
                        TextField("Prize", text: $cashOutText)
                            .keyboardType(.decimalPad)
                        TextField("Finishing place", text: $placeText)
                            .keyboardType(.numberPad)
                    } else {
                        TextField("Cash-out", text: $cashOutText)
                            .keyboardType(.decimalPad)
                    }
                } header: {
                    Text("Amounts")
                } footer: {
                    Text("Empty amounts count as zero. Profit is cash-out minus buy-in and rebuys.")
                }
                Section {
                    TextEditor(text: $notes)
                        .frame(minHeight: 140)
                } header: {
                    Text("Notes")
                } footer: {
                    Text("Long notes are fully readable on the session detail screen.")
                }
            }
            .navigationTitle(existing == nil ? Text("Add session") : Text("Edit session"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!amountsValid)
                }
            }
            .onAppear {
                if let existing, buyInText.isEmpty, rebuyText.isEmpty,
                   cashOutText.isEmpty {
                    buyInText = Money.editableText(minor: existing.buyInMinor,
                                                   currency: data.currency)
                    rebuyText = Money.editableText(minor: existing.rebuyMinor,
                                                   currency: data.currency)
                    cashOutText = Money.editableText(minor: existing.cashOutMinor,
                                                     currency: data.currency)
                }
            }
        }
    }

    private var amountsValid: Bool {
        [buyInText, rebuyText, cashOutText].allSatisfy { text in
            text.trimmingCharacters(in: .whitespaces).isEmpty
                || Money.parse(text, currency: data.currency) != nil
        }
    }

    @MainActor
    private func save() {
        guard let bankroll = data.currentBankroll else { return }
        let durationMinutes: Int
        if useEndDate {
            durationMinutes = max(0, Int(endDate.timeIntervalSince(startDate) / 60))
        } else {
            let hours = Int(durationHoursText) ?? 0
            let minutes = Int(durationMinutesText) ?? 0
            durationMinutes = max(0, hours * 60 + minutes)
        }
        let record = SessionRecord(
            id: existing?.id ?? UUID(),
            bankrollID: existing?.bankrollID ?? bankroll.id,
            startDate: startDate,
            endDate: useEndDate ? endDate : nil,
            durationMinutes: durationMinutes,
            gameType: gameType,
            customGame: customGame,
            stakes: stakes,
            location: location,
            buyInMinor: Money.parse(buyInText, currency: data.currency) ?? 0,
            rebuyMinor: Money.parse(rebuyText, currency: data.currency) ?? 0,
            cashOutMinor: Money.parse(cashOutText, currency: data.currency) ?? 0,
            isTournament: isTournament,
            finishingPlace: isTournament ? Int(placeText) : nil,
            notes: notes)
        if existing == nil {
            data.addSession(record)
        } else {
            data.updateSession(record)
        }
        dismiss()
    }
}

/// Session detail: every field, notes in full and selectable.
struct SessionDetailView: View {
    var sessionID: UUID

    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var languageSettings: LanguageSettings
    @State private var showingEdit = false

    var body: some View {
        Group {
            if let session = data.sessions.first(where: { $0.id == sessionID }) {
                detail(session)
            } else {
                ContentUnavailableView {
                    Label("Session not found", systemImage: "questionmark.circle")
                }
            }
        }
        .navigationTitle("Session")
        .navigationBarTitleDisplayMode(.inline)
    }

    @MainActor
    private func detail(_ session: SessionRecord) -> some View {
        let language = languageSettings.language
        return List {
            Section {
                LabeledContent("Date") {
                    Text(session.startDate, style: .date)
                }
                if let endDate = session.endDate {
                    LabeledContent("End") {
                        Text(endDate, style: .time)
                    }
                }
                LabeledContent("Duration") {
                    Text(verbatim: Format.durationText(minutes: session.durationMinutes))
                }
                LabeledContent("Game") {
                    Text(verbatim: session.gameDisplayName)
                }
                if !session.stakes.isEmpty {
                    LabeledContent("Stakes") {
                        Text(verbatim: session.stakes)
                    }
                }
                if !session.location.isEmpty {
                    LabeledContent("Location") {
                        Text(verbatim: session.location)
                    }
                }
                if session.isTournament {
                    LabeledContent("Type") {
                        Text("Tournament")
                    }
                    if let place = session.finishingPlace {
                        LabeledContent("Finishing place") {
                            Text(verbatim: String(place))
                        }
                    }
                }
            }
            Section {
                LabeledContent("Buy-in") {
                    Text(verbatim: Format.money(session.buyInMinor, data: data,
                                                language: language))
                }
                LabeledContent("Rebuys (total)") {
                    Text(verbatim: Format.money(session.rebuyMinor, data: data,
                                                language: language))
                }
                if session.isTournament {
                    LabeledContent("Prize") {
                        Text(verbatim: Format.money(session.cashOutMinor, data: data,
                                                    language: language))
                    }
                } else {
                    LabeledContent("Cash-out") {
                        Text(verbatim: Format.money(session.cashOutMinor, data: data,
                                                    language: language))
                    }
                }
                LabeledContent("Profit") {
                    ProfitText(minor: session.profitMinor,
                               text: Format.money(session.profitMinor, data: data,
                                                  language: language,
                                                  showPlus: true))
                        .bold()
                }
                LabeledContent("Hourly rate") {
                    Text(verbatim: Format.hourly(session.hourlyMinor, data: data,
                                                 language: language))
                }
            } header: {
                Text("Amounts")
            }
            if !session.notes.isEmpty {
                Section {
                    Text(verbatim: session.notes)
                        .textSelection(.enabled)
                } header: {
                    Text("Notes")
                }
            }
            Section {
                Button("Edit session") { showingEdit = true }
            }
        }
        .sheet(isPresented: $showingEdit) {
            SessionEditView(existing: session)
        }
    }
}
