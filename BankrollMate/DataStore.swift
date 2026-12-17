import Foundation

/// Everything persisted on device. Local-first by design: the
/// original app's backup server died and took years of records with
/// it, so BankrollMate has no server at all. Every mutation saves
/// immediately (atomic write, previous generation kept as backup).
struct PersistedState: Codable {
    var bankrolls: [Bankroll]
    var sessions: [SessionRecord]
    var liveSession: LiveSession?
    var savedLocations: [String]
    var currentBankrollID: UUID?
    var currencyCode: String

    static var empty: PersistedState {
        let bankroll = Bankroll(name: "Main")
        return PersistedState(
            bankrolls: [bankroll],
            sessions: [],
            liveSession: nil,
            savedLocations: [],
            currentBankrollID: bankroll.id,
            currencyCode: CurrencyOption.usd.rawValue)
    }
}

@MainActor
final class DataStore: ObservableObject {
    @Published private(set) var bankrolls: [Bankroll] = []
    @Published private(set) var sessions: [SessionRecord] = []
    @Published private(set) var liveSession: LiveSession?
    @Published private(set) var savedLocations: [String] = []
    @Published var currentBankrollID: UUID? {
        didSet { save() }
    }
    @Published var currency: CurrencyOption {
        didSet { save() }
    }

    private var isLoading = true

    init() {
        currency = .usd
        load()
        isLoading = false
    }

    // MARK: Derived

    var currentBankroll: Bankroll? {
        if let id = currentBankrollID,
           let found = bankrolls.first(where: { $0.id == id }) {
            return found
        }
        return bankrolls.first
    }

    /// Sessions in the current bankroll, newest first.
    var currentSessions: [SessionRecord] {
        guard let bankroll = currentBankroll else { return [] }
        return sessions
            .filter { $0.bankrollID == bankroll.id }
            .sorted { $0.startDate > $1.startDate }
    }

    /// Saved locations plus any location used in a session.
    var allLocations: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for location in savedLocations + sessions.map({ $0.location }) {
            let trimmed = location.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty && !seen.contains(trimmed) {
                seen.insert(trimmed)
                result.append(trimmed)
            }
        }
        return result.sorted()
    }

    // MARK: Bankrolls

    func addBankroll(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return }
        let bankroll = Bankroll(name: trimmed)
        bankrolls.append(bankroll)
        currentBankrollID = bankroll.id
        save()
    }

    func renameBankroll(id: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return }
        if let index = bankrolls.firstIndex(where: { $0.id == id }) {
            bankrolls[index].name = trimmed
            save()
        }
    }

    /// Deleting a bankroll deletes its sessions; the UI confirms
    /// first and offers CSV export. The last bankroll cannot go.
    func deleteBankroll(id: UUID) {
        if bankrolls.count <= 1 { return }
        bankrolls.removeAll { $0.id == id }
        sessions.removeAll { $0.bankrollID == id }
        if liveSession?.bankrollID == id {
            liveSession = nil
        }
        if currentBankrollID == id {
            currentBankrollID = bankrolls.first?.id
        }
        save()
    }

    // MARK: Sessions

    func addSession(_ session: SessionRecord) {
        sessions.append(session)
        rememberLocation(session.location)
        save()
    }

    func updateSession(_ session: SessionRecord) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
            rememberLocation(session.location)
            save()
        }
    }

    func deleteSession(id: UUID) {
        sessions.removeAll { $0.id == id }
        save()
    }

    func deleteSessions(ids: [UUID]) {
        let idSet = Set(ids)
        sessions.removeAll { idSet.contains($0.id) }
        save()
    }

    // MARK: Live session

    func startLiveSession(_ live: LiveSession) {
        liveSession = live
        rememberLocation(live.location)
        save()
    }

    func updateLiveSession(_ live: LiveSession) {
        liveSession = live
        save()
    }

    func pauseLiveSession(now: Date = Date()) {
        guard var live = liveSession, let since = live.runningSince else { return }
        live.accumulatedSeconds += max(0, Int(now.timeIntervalSince(since)))
        live.runningSince = nil
        liveSession = live
        save()
    }

    func resumeLiveSession(now: Date = Date()) {
        guard var live = liveSession, live.runningSince == nil else { return }
        live.runningSince = now
        liveSession = live
        save()
    }

    func addLiveRebuy(minor: Int64) {
        guard var live = liveSession else { return }
        live.rebuyMinor += minor
        liveSession = live
        save()
    }

    func discardLiveSession() {
        liveSession = nil
        save()
    }

    /// Finish the live session into a stored record. Duration is
    /// the timer's elapsed time rounded to the nearest minute.
    func finishLiveSession(cashOutMinor: Int64, finishingPlace: Int?,
                           notes: String, now: Date = Date()) {
        guard let live = liveSession else { return }
        let elapsed = live.elapsedSeconds(now: now)
        let minutes = Int((Double(elapsed) / 60.0).rounded())
        let record = SessionRecord(
            bankrollID: live.bankrollID,
            startDate: live.startedAt,
            endDate: now,
            durationMinutes: minutes,
            gameType: live.gameType,
            customGame: live.customGame,
            stakes: live.stakes,
            location: live.location,
            buyInMinor: live.buyInMinor,
            rebuyMinor: live.rebuyMinor,
            cashOutMinor: cashOutMinor,
            isTournament: live.isTournament,
            finishingPlace: finishingPlace,
            notes: notes)
        sessions.append(record)
        liveSession = nil
        save()
    }

    // MARK: Locations

    func addLocation(_ name: String) {
        rememberLocation(name)
        save()
    }

    func deleteLocation(_ name: String) {
        savedLocations.removeAll { $0 == name }
        save()
    }

    private func rememberLocation(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty && !savedLocations.contains(trimmed) {
            savedLocations.append(trimmed)
        }
    }

    // MARK: Import

    /// Adds imported sessions, skipping IDs that already exist.
    /// Returns how many were actually added.
    func importSessions(_ imported: [SessionRecord]) -> Int {
        let existingIDs = Set(sessions.map { $0.id })
        var added = 0
        for session in imported where !existingIDs.contains(session.id) {
            sessions.append(session)
            rememberLocation(session.location)
            added += 1
        }
        if added > 0 { save() }
        return added
    }

    // MARK: Persistence

    private var stateFileURL: URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("bankrollmate-state.json")
    }

    private var backupFileURL: URL {
        stateFileURL.appendingPathExtension("bak")
    }

    private func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        for url in [stateFileURL, backupFileURL] {
            if let data = try? Data(contentsOf: url),
               let state = try? decoder.decode(PersistedState.self, from: data) {
                apply(state)
                return
            }
        }
        // Nothing readable. If a state file exists but is corrupt,
        // move it aside instead of overwriting it silently — the
        // records may still be recoverable by hand.
        if FileManager.default.fileExists(atPath: stateFileURL.path) {
            let stamp = Int(Date().timeIntervalSince1970)
            let aside = stateFileURL.appendingPathExtension("corrupt-\(stamp)")
            try? FileManager.default.moveItem(at: stateFileURL, to: aside)
        }
        apply(.empty)
    }

    private func apply(_ state: PersistedState) {
        bankrolls = state.bankrolls.isEmpty ? [Bankroll(name: "Main")] : state.bankrolls
        sessions = state.sessions
        liveSession = state.liveSession
        savedLocations = state.savedLocations
        currentBankrollID = state.currentBankrollID ?? bankrolls.first?.id
        currency = CurrencyOption(rawValue: state.currencyCode) ?? .usd
    }

    /// Autosave on every change. Writes atomically and keeps the
    /// previous generation as a backup.
    func save() {
        if isLoading { return }
        let state = PersistedState(
            bankrolls: bankrolls,
            sessions: sessions,
            liveSession: liveSession,
            savedLocations: savedLocations,
            currentBankrollID: currentBankrollID,
            currencyCode: currency.rawValue)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        let url = stateFileURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: backupFileURL)
            try? FileManager.default.copyItem(at: url, to: backupFileURL)
        }
        try? data.write(to: url, options: [.atomic])
    }
}
