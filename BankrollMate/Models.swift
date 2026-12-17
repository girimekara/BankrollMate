import Foundation

// MARK: - Money
//
// All amounts are stored as integer minor units (cents). Totals are
// never accumulated in Double, so years of records cannot drift —
// the original app's users lost records entirely; ours must at least
// never quietly change them.

enum CurrencyOption: String, CaseIterable, Identifiable {
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"
    case jpy = "JPY"
    case cad = "CAD"
    case aud = "AUD"
    case chf = "CHF"
    case cny = "CNY"
    case krw = "KRW"
    case hkd = "HKD"

    var id: String { rawValue }

    /// Digits after the decimal point for this currency.
    var fractionDigits: Int {
        switch self {
        case .jpy, .krw:
            return 0
        default:
            return 2
        }
    }

    var minorPerMajor: Int64 {
        fractionDigits == 0 ? 1 : 100
    }
}

enum Money {
    /// Parse user input like "300", "300.50", "1,000", "-50" into
    /// minor units. Returns nil for anything unparseable. Uses
    /// Decimal so "0.1"-style values never pick up binary error.
    static func parse(_ text: String, currency: CurrencyOption) -> Int64? {
        let cleaned = text
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        if cleaned.isEmpty { return nil }
        // Decimal(string:) parses a numeric prefix ("12abc" -> 12),
        // so validate the whole string first.
        let digits = cleaned.filter { $0.isNumber }
        let allowed = CharacterSet(charactersIn: "-0123456789.")
        if digits.isEmpty
            || cleaned.unicodeScalars.contains(where: { !allowed.contains($0) })
            || cleaned.filter({ $0 == "." }).count > 1
            || cleaned.dropFirst().contains("-") {
            return nil
        }
        guard let value = Decimal(string: cleaned) else { return nil }
        var scaled = value * Decimal(currency.minorPerMajor)
        var rounded = Decimal()
        NSDecimalRound(&rounded, &scaled, 0, .plain)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    /// Plain editable text for a text field, e.g. 30050 -> "300.50"
    /// (USD) or 1500 -> "1500" (JPY). No grouping, no symbol.
    static func editableText(minor: Int64, currency: CurrencyOption) -> String {
        if currency.fractionDigits == 0 {
            return String(minor)
        }
        let sign = minor < 0 ? "-" : ""
        let absMinor = minor < 0 ? -minor : minor
        let major = absMinor / 100
        let cents = absMinor % 100
        let centsText = cents < 10 ? "0\(cents)" : "\(cents)"
        return "\(sign)\(major).\(centsText)"
    }

    /// Display text with currency symbol, e.g. "+$1,250.00" / "-¥3,000".
    /// Sign handling is explicit so profit/loss reads at a glance.
    static func formatted(minor: Int64, currency: CurrencyOption,
                          locale: Locale, showPlus: Bool = false) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency.rawValue
        formatter.locale = locale
        formatter.minimumFractionDigits = currency.fractionDigits
        formatter.maximumFractionDigits = currency.fractionDigits
        let major = Decimal(minor) / Decimal(currency.minorPerMajor)
        let number = NSDecimalNumber(decimal: major)
        let base = formatter.string(from: number) ?? editableText(minor: minor, currency: currency)
        if showPlus && minor > 0 {
            return "+" + base
        }
        return base
    }
}

// MARK: - Game types

enum GameType: String, Codable, CaseIterable, Identifiable {
    case nlh = "NLH"
    case plo = "PLO"
    case limit = "Limit"
    case other = "Other"

    var id: String { rawValue }
}

// MARK: - Records

struct Bankroll: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

/// One finished session. Amounts are integer minor units.
/// Profit = cashOut - buyIn - rebuys. For tournaments, cashOut is
/// the prize (0 when out of the money).
struct SessionRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var bankrollID: UUID
    var startDate: Date
    var endDate: Date?
    var durationMinutes: Int
    var gameType: GameType
    var customGame: String
    var stakes: String
    var location: String
    var buyInMinor: Int64
    var rebuyMinor: Int64
    var cashOutMinor: Int64
    var isTournament: Bool
    var finishingPlace: Int?
    var notes: String

    init(id: UUID = UUID(), bankrollID: UUID, startDate: Date = Date(),
         endDate: Date? = nil, durationMinutes: Int = 0,
         gameType: GameType = .nlh, customGame: String = "",
         stakes: String = "", location: String = "",
         buyInMinor: Int64 = 0, rebuyMinor: Int64 = 0,
         cashOutMinor: Int64 = 0, isTournament: Bool = false,
         finishingPlace: Int? = nil, notes: String = "") {
        self.id = id
        self.bankrollID = bankrollID
        self.startDate = startDate
        self.endDate = endDate
        self.durationMinutes = durationMinutes
        self.gameType = gameType
        self.customGame = customGame
        self.stakes = stakes
        self.location = location
        self.buyInMinor = buyInMinor
        self.rebuyMinor = rebuyMinor
        self.cashOutMinor = cashOutMinor
        self.isTournament = isTournament
        self.finishingPlace = finishingPlace
        self.notes = notes
    }

    var profitMinor: Int64 {
        cashOutMinor - buyInMinor - rebuyMinor
    }

    /// Display name for the game: custom name wins for "Other".
    var gameDisplayName: String {
        if gameType == .other && !customGame.isEmpty {
            return customGame
        }
        return gameType.rawValue
    }

    /// Profit per hour in minor units, nil when duration is zero
    /// (shown as "—", never a divide-by-zero).
    var hourlyMinor: Double? {
        Stats.hourlyMinor(profitMinor: profitMinor,
                          durationMinutes: durationMinutes)
    }
}

/// An in-progress session, persisted on every change so killing the
/// app mid-session loses nothing.
struct LiveSession: Codable, Equatable {
    var bankrollID: UUID
    var startedAt: Date
    /// Seconds banked from completed running stretches.
    var accumulatedSeconds: Int
    /// Non-nil while the timer is running.
    var runningSince: Date?
    var gameType: GameType
    var customGame: String
    var stakes: String
    var location: String
    var buyInMinor: Int64
    var rebuyMinor: Int64
    var isTournament: Bool
    var notes: String

    var isRunning: Bool { runningSince != nil }

    func elapsedSeconds(now: Date) -> Int {
        var total = accumulatedSeconds
        if let since = runningSince {
            total += max(0, Int(now.timeIntervalSince(since)))
        }
        return total
    }
}

// MARK: - Statistics (pure functions, numerically checked)

enum Stats {
    static func totalProfitMinor(_ sessions: [SessionRecord]) -> Int64 {
        sessions.reduce(Int64(0)) { $0 + $1.profitMinor }
    }

    static func totalMinutes(_ sessions: [SessionRecord]) -> Int {
        sessions.reduce(0) { $0 + max(0, $1.durationMinutes) }
    }

    /// Minor units per hour. Nil when total time is zero.
    static func hourlyMinor(profitMinor: Int64, durationMinutes: Int) -> Double? {
        if durationMinutes <= 0 { return nil }
        return Double(profitMinor) * 60.0 / Double(durationMinutes)
    }

    static func hourlyMinor(_ sessions: [SessionRecord]) -> Double? {
        hourlyMinor(profitMinor: totalProfitMinor(sessions),
                    durationMinutes: totalMinutes(sessions))
    }

    /// Fraction of sessions with profit > 0. Break-even is not a
    /// win. Nil when there are no sessions.
    static func winRate(_ sessions: [SessionRecord]) -> Double? {
        if sessions.isEmpty { return nil }
        let wins = sessions.filter { $0.profitMinor > 0 }.count
        return Double(wins) / Double(sessions.count)
    }

    static func bestSession(_ sessions: [SessionRecord]) -> SessionRecord? {
        sessions.max { $0.profitMinor < $1.profitMinor }
    }

    static func worstSession(_ sessions: [SessionRecord]) -> SessionRecord? {
        sessions.min { $0.profitMinor < $1.profitMinor }
    }

    /// Cumulative profit points in date order, for the bankroll
    /// graph. Starts from a zero point just before the first
    /// session so a single session still draws a line.
    static func cumulativePoints(_ sessions: [SessionRecord]) -> [(date: Date, profitMinor: Int64)] {
        let sorted = sessions.sorted { $0.startDate < $1.startDate }
        guard let first = sorted.first else { return [] }
        var points: [(date: Date, profitMinor: Int64)] = [
            (date: first.startDate.addingTimeInterval(-3600), profitMinor: 0)
        ]
        var running: Int64 = 0
        for session in sorted {
            running += session.profitMinor
            points.append((date: session.startDate, profitMinor: running))
        }
        return points
    }
}

/// One row of a breakdown (by game / stakes / location).
struct BreakdownRow: Identifiable {
    var key: String
    var sessionCount: Int
    var profitMinor: Int64
    var minutes: Int

    var id: String { key }

    var hourlyMinor: Double? {
        Stats.hourlyMinor(profitMinor: profitMinor, durationMinutes: minutes)
    }
}

enum Breakdowns {
    static func rows(_ sessions: [SessionRecord],
                     key: (SessionRecord) -> String) -> [BreakdownRow] {
        var grouped: [String: BreakdownRow] = [:]
        for session in sessions {
            let rawKey = key(session).trimmingCharacters(in: .whitespaces)
            let groupKey = rawKey.isEmpty ? "—" : rawKey
            var row = grouped[groupKey] ?? BreakdownRow(
                key: groupKey, sessionCount: 0, profitMinor: 0, minutes: 0)
            row.sessionCount += 1
            row.profitMinor += session.profitMinor
            row.minutes += max(0, session.durationMinutes)
            grouped[groupKey] = row
        }
        return grouped.values.sorted { $0.profitMinor > $1.profitMinor }
    }
}
