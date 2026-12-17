import SwiftUI

/// Pro: profit / hours / hourly by game type, stakes, location.
struct BreakdownsView: View {
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var languageSettings: LanguageSettings
    @State private var showingPaywall = false

    var body: some View {
        NavigationStack {
            Group {
                if UnlockLimits.canUseBreakdowns(isPro: store.isPro) {
                    breakdownList
                } else {
                    lockedView
                }
            }
            .navigationTitle("Breakdowns")
            .sheet(isPresented: $showingPaywall) {
                PaywallView()
            }
        }
    }

    private var lockedView: some View {
        VStack(spacing: 16) {
            ContentUnavailableView {
                Label("Breakdowns are a Pro feature",
                      systemImage: "chart.bar.xaxis")
            } description: {
                Text("See profit, hours, and hourly rate by game type, stakes, and location.")
            }
            Button("See Pro") { showingPaywall = true }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    @MainActor
    private var breakdownList: some View {
        let sessions = data.currentSessions
        return List {
            breakdownSection(titleKey: "By game",
                             rows: Breakdowns.rows(sessions) { $0.gameDisplayName })
            breakdownSection(titleKey: "By stakes",
                             rows: Breakdowns.rows(sessions) { $0.stakes })
            breakdownSection(titleKey: "By location",
                             rows: Breakdowns.rows(sessions) { $0.location })
        }
    }

    @MainActor
    private func breakdownSection(titleKey: String,
                                  rows: [BreakdownRow]) -> some View {
        Section {
            if rows.isEmpty {
                Text("No sessions yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows) { row in
                    breakdownRow(row)
                }
            }
        } header: {
            Text(LocalizedStringKey(titleKey))
        }
    }

    @MainActor
    private func breakdownRow(_ row: BreakdownRow) -> some View {
        let language = languageSettings.language
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.key)
                    .font(.headline)
                Text(verbatim: detailText(row))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            ProfitText(minor: row.profitMinor,
                       text: Format.money(row.profitMinor, data: data,
                                          language: language,
                                          showPlus: true))
                .bold()
        }
    }

    @MainActor
    private func detailText(_ row: BreakdownRow) -> String {
        let language = languageSettings.language
        let hours = Format.hoursText(minutes: row.minutes)
        let hourly = Format.hourly(row.hourlyMinor, data: data, language: language)
        let sessionsLabel = language.string("sessions")
        let hoursLabel = language.string("hours")
        let hourlyLabel = language.string("per hour")
        return "\(row.sessionCount) \(sessionsLabel) · \(hours) \(hoursLabel) · \(hourly) \(hourlyLabel)"
    }
}
