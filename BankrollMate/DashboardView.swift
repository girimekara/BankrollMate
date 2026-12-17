import SwiftUI
import Charts

struct DashboardView: View {
    @EnvironmentObject private var data: DataStore
    @EnvironmentObject private var languageSettings: LanguageSettings
    @State private var showingLiveStart = false
    @State private var showingAddSession = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if data.bankrolls.count > 1 {
                        bankrollPicker
                    }
                    if data.liveSession != nil {
                        LiveCardView()
                    } else {
                        Button {
                            showingLiveStart = true
                        } label: {
                            Label("Start live session", systemImage: "timer")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    summarySection
                    chartSection
                    bestWorstSection
                }
                .padding()
            }
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAddSession = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("Add session"))
                }
            }
            .sheet(isPresented: $showingLiveStart) {
                LiveStartView()
            }
            .sheet(isPresented: $showingAddSession) {
                SessionEditView(existing: nil)
            }
        }
    }

    private var bankrollPicker: some View {
        Picker("Bankroll", selection: Binding(
            get: { data.currentBankroll?.id ?? data.bankrolls.first?.id ?? UUID() },
            set: { data.currentBankrollID = $0 }
        )) {
            ForEach(data.bankrolls) { bankroll in
                Text(verbatim: bankroll.name).tag(bankroll.id)
            }
        }
        .pickerStyle(.segmented)
    }

    @MainActor
    private var summarySection: some View {
        let sessions = data.currentSessions
        let language = languageSettings.language
        let profit = Stats.totalProfitMinor(sessions)
        let winRate = Stats.winRate(sessions)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Total profit")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ProfitText(minor: profit,
                           text: Format.money(profit, data: data,
                                              language: language,
                                              showPlus: true))
                    .font(.largeTitle.bold())
            }
            HStack(spacing: 12) {
                statBox(titleKey: "Hourly rate",
                        value: Format.hourly(Stats.hourlyMinor(sessions),
                                             data: data, language: language))
                statBox(titleKey: "Win rate",
                        value: winRate.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
            }
            HStack(spacing: 12) {
                statBox(titleKey: "Sessions",
                        value: String(sessions.count))
                statBox(titleKey: "Hours played",
                        value: Format.hoursText(minutes: Stats.totalMinutes(sessions)))
            }
        }
    }

    private func statBox(titleKey: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LocalizedStringKey(titleKey))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.title3.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    @MainActor
    private var chartSection: some View {
        let points = Stats.cumulativePoints(data.currentSessions)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Bankroll graph")
                .font(.headline)
            if points.isEmpty {
                ContentUnavailableView {
                    Label("No sessions yet", systemImage: "chart.xyaxis.line")
                } description: {
                    Text("Log a session or start a live session and your bankroll graph will appear here.")
                }
                .frame(height: 180)
            } else {
                Chart(Array(points.enumerated()), id: \.offset) { entry in
                    let point = entry.element
                    AreaMark(
                        x: .value("Date", point.date),
                        y: .value("Profit", majorValue(point.profitMinor)))
                        .foregroundStyle(Color.green.opacity(0.18))
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Profit", majorValue(point.profitMinor)))
                        .foregroundStyle(Color.green)
                    PointMark(
                        x: .value("Date", point.date),
                        y: .value("Profit", majorValue(point.profitMinor)))
                        .foregroundStyle(Color.green)
                }
                .frame(height: 220)
            }
        }
    }

    @MainActor
    private func majorValue(_ minor: Int64) -> Double {
        Double(minor) / Double(data.currency.minorPerMajor)
    }

    @MainActor
    private var bestWorstSection: some View {
        let sessions = data.currentSessions
        let language = languageSettings.language
        return VStack(alignment: .leading, spacing: 8) {
            if let best = Stats.bestSession(sessions) {
                HStack {
                    Text("Best session")
                    Spacer()
                    ProfitText(minor: best.profitMinor,
                               text: Format.money(best.profitMinor, data: data,
                                                  language: language,
                                                  showPlus: true))
                        .bold()
                }
            }
            if let worst = Stats.worstSession(sessions), sessions.count > 1 {
                HStack {
                    Text("Worst session")
                    Spacer()
                    ProfitText(minor: worst.profitMinor,
                               text: Format.money(worst.profitMinor, data: data,
                                                  language: language,
                                                  showPlus: true))
                        .bold()
                }
            }
        }
    }
}
