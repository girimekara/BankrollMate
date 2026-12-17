import Foundation

/// CSV export/import. Export is FREE — the original app trapped
/// records behind a dead backup server, so getting your data out
/// is the core fix, never a paywall.
enum CSVService {
    static let header = [
        "id", "date", "endDate", "durationMinutes", "bankroll",
        "gameType", "customGame", "stakes", "location",
        "buyIn", "rebuys", "cashOut", "profit", "currency",
        "isTournament", "finishingPlace", "notes"
    ]

    static func export(sessions: [SessionRecord],
                       bankrolls: [Bankroll],
                       currency: CurrencyOption) -> String {
        let iso = ISO8601DateFormatter()
        var lines = [header.joined(separator: ",")]
        let sorted = sessions.sorted { $0.startDate < $1.startDate }
        for session in sorted {
            let bankrollName = bankrolls.first { $0.id == session.bankrollID }?.name ?? ""
            let fields: [String] = [
                session.id.uuidString,
                iso.string(from: session.startDate),
                session.endDate.map { iso.string(from: $0) } ?? "",
                String(session.durationMinutes),
                bankrollName,
                session.gameType.rawValue,
                session.customGame,
                session.stakes,
                session.location,
                Money.editableText(minor: session.buyInMinor, currency: currency),
                Money.editableText(minor: session.rebuyMinor, currency: currency),
                Money.editableText(minor: session.cashOutMinor, currency: currency),
                Money.editableText(minor: session.profitMinor, currency: currency),
                currency.rawValue,
                session.isTournament ? "1" : "0",
                session.finishingPlace.map { String($0) } ?? "",
                session.notes
            ]
            lines.append(fields.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    struct ImportResult {
        var sessions: [SessionRecord]
        var skippedRows: Int
    }

    /// Tolerant import: header names matched case-insensitively,
    /// bad rows skipped and counted, never a crash. Rows land in
    /// the given bankroll (the current one).
    static func parseImport(_ text: String, bankrollID: UUID,
                            currency: CurrencyOption) -> ImportResult {
        let rows = parseRows(text)
        guard let headerRow = rows.first else {
            return ImportResult(sessions: [], skippedRows: 0)
        }
        var columnIndex: [String: Int] = [:]
        for (index, name) in headerRow.enumerated() {
            columnIndex[name.trimmingCharacters(in: .whitespaces).lowercased()] = index
        }
        func field(_ row: [String], _ names: [String]) -> String {
            for name in names {
                if let index = columnIndex[name], index < row.count {
                    return row[index].trimmingCharacters(in: .whitespaces)
                }
            }
            return ""
        }

        let iso = ISO8601DateFormatter()
        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "yyyy-MM-dd"

        var sessions: [SessionRecord] = []
        var skipped = 0
        for row in rows.dropFirst() {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                continue
            }
            let dateText = field(row, ["date", "startdate", "start"])
            let date = iso.date(from: dateText) ?? dayFormatter.date(from: dateText)
            let buyIn = Money.parse(field(row, ["buyin", "buy-in", "buy in"]),
                                    currency: currency)
            let cashOut = Money.parse(field(row, ["cashout", "cash-out", "cash out", "prize"]),
                                      currency: currency)
            guard let startDate = date, let buyInMinor = buyIn,
                  let cashOutMinor = cashOut else {
                skipped += 1
                continue
            }
            let rebuyMinor = Money.parse(field(row, ["rebuys", "rebuy"]),
                                         currency: currency) ?? 0
            let duration = Int(field(row, ["durationminutes", "duration", "minutes"])) ?? 0
            let gameRaw = field(row, ["gametype", "game", "type"])
            let gameType = GameType.allCases.first {
                $0.rawValue.lowercased() == gameRaw.lowercased()
            } ?? .other
            let customGame = field(row, ["customgame"])
            let tournamentText = field(row, ["istournament", "tournament"]).lowercased()
            let isTournament = tournamentText == "1" || tournamentText == "true"
                || tournamentText == "yes"
            let place = Int(field(row, ["finishingplace", "finish"]))
            let idText = field(row, ["id"])
            let id = UUID(uuidString: idText) ?? UUID()
            let endText = field(row, ["enddate", "end"])
            let endDate = iso.date(from: endText) ?? dayFormatter.date(from: endText)

            sessions.append(SessionRecord(
                id: id,
                bankrollID: bankrollID,
                startDate: startDate,
                endDate: endDate,
                durationMinutes: max(0, duration),
                gameType: gameType,
                customGame: gameType == .other && customGame.isEmpty
                    && !gameRaw.isEmpty && gameRaw.lowercased() != "other"
                    ? gameRaw : customGame,
                stakes: field(row, ["stakes", "blinds"]),
                location: field(row, ["location", "venue", "place name"]),
                buyInMinor: buyInMinor,
                rebuyMinor: rebuyMinor,
                cashOutMinor: cashOutMinor,
                isTournament: isTournament,
                finishingPlace: place,
                notes: field(row, ["notes", "note", "memo"])))
        }
        return ImportResult(sessions: sessions, skippedRows: skipped)
    }

    /// Minimal RFC 4180 row parser: quoted fields, doubled quotes,
    /// commas and newlines inside quotes.
    static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var chars = Array(text)
        chars.append("\n")
        var i = 0
        while i < chars.count {
            let char = chars[i]
            if inQuotes {
                if char == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(char)
                }
            } else if char == "\"" && field.isEmpty {
                inQuotes = true
            } else if char == "," {
                row.append(field)
                field = ""
            } else if char == "\n" || char == "\r" {
                if char == "\r" && i + 1 < chars.count && chars[i + 1] == "\n" {
                    i += 1
                }
                row.append(field)
                field = ""
                rows.append(row)
                row = []
            } else {
                field.append(char)
            }
            i += 1
        }
        return rows
    }
}
