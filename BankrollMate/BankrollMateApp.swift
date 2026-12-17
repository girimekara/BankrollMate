import SwiftUI

@main
struct BankrollMateApp: App {
    @StateObject private var store = StoreManager()
    @StateObject private var data = DataStore()
    @StateObject private var languageSettings = LanguageSettings()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(data)
                .environmentObject(languageSettings)
        }
    }
}
