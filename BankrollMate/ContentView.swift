import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var languageSettings: LanguageSettings
    // Kept outside the language-identity rebuild below so switching
    // language stays on the current tab.
    // Screenshot mode (CI only): launching with
    // `-screenshotTab <n>` preselects tab n so Codemagic can
    // capture each tab. Launch arguments land in the
    // NSArgumentDomain, so UserDefaults reads them back.
    // Without the argument this is 0, exactly as before.
    @State private var selectedTab =
        UserDefaults.standard.integer(forKey: "screenshotTab")

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "chart.xyaxis.line")
                }
                .tag(0)
            HistoryView()
                .tabItem {
                    Label("History", systemImage: "list.bullet.rectangle")
                }
                .tag(1)
            BreakdownsView()
                .tabItem {
                    Label("Breakdowns", systemImage: "chart.bar.xaxis")
                }
                .tag(2)
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(3)
        }
        // In-app language selection: the environment locale drives
        // all view-literal strings, and a fresh identity makes tab
        // labels and navigation titles re-resolve immediately,
        // without an app restart. (ClefMate pattern.)
        .environment(\.locale, languageSettings.language.locale)
        .id(languageSettings.language)
    }
}

/// Shared formatting helpers for views. Reading the data store
/// means these must run on the main actor.
@MainActor
enum Format {
    static func money(_ minor: Int64, data: DataStore,
                      language: AppLanguage, showPlus: Bool = false) -> String {
        Money.formatted(minor: minor, currency: data.currency,
                        locale: language.locale, showPlus: showPlus)
    }

    /// Hourly rate text, "—" when there is no timed play.
    static func hourly(_ hourlyMinor: Double?, data: DataStore,
                       language: AppLanguage) -> String {
        guard let hourlyMinor else { return "—" }
        let rounded = Int64(hourlyMinor.rounded())
        return money(rounded, data: data, language: language, showPlus: true)
    }

    static func hoursText(minutes: Int) -> String {
        let hours = Double(minutes) / 60.0
        return String(format: "%.1f", hours)
    }

    static func durationText(minutes: Int) -> String {
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 {
            return "\(rest)m"
        }
        if rest == 0 {
            return "\(hours)h"
        }
        return "\(hours)h \(rest)m"
    }

    static func elapsedText(seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        return String(format: "%d:%02d:%02d", hours, minutes, secs)
    }
}

/// Profit text coloured green/red with explicit Color on both
/// sides of the ternary (bare .green/.red breaks inference in
/// foregroundStyle in some contexts — a previous build lesson).
struct ProfitText: View {
    var minor: Int64
    var text: String

    var body: some View {
        Text(verbatim: text)
            .foregroundStyle(minor >= 0 ? Color.green : Color.red)
    }
}
