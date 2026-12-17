import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: StoreManager
    @EnvironmentObject private var languageSettings: LanguageSettings
    @Environment(\.dismiss) private var dismiss

    private var features: [(icon: String, text: String)] {
        let language = languageSettings.language
        return [
            ("wallet.pass", language.string(
                "Multiple bankrolls (cash, tournament, online…)")),
            ("chart.bar.xaxis", language.string(
                "Breakdowns by game type, stakes, and location")),
            ("line.3.horizontal.decrease.circle", language.string(
                "Advanced history filters"))
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("BankrollMate Pro")
                            .font(.title2.bold())
                        Text("One-time purchase. No subscription, ever.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                Section("Everything in Pro") {
                    ForEach(features, id: \.text) { feature in
                        Label(feature.text, systemImage: feature.icon)
                    }
                }
                Section {
                    Button {
                        Task { await store.purchase() }
                    } label: {
                        HStack {
                            Text("Unlock Pro")
                            Spacer()
                            Text(store.product?.displayPrice ?? "$9.99")
                                .bold()
                        }
                    }
                    Button("Restore Purchase") {
                        Task { await store.restorePurchases() }
                    }
                    if let message = store.purchaseMessage {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    Text("Session logging, the live timer, dashboard, graph, full history, and CSV export/import stay free forever. Your records are never locked in.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Pro")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onChange(of: store.isPro) { _, isPro in
                if isPro { dismiss() }
            }
        }
    }
}
