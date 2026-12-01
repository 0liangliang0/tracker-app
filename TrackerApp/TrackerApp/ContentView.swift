import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: Store
    @AppStorage("tracker.darkMode") private var darkMode = false

    var body: some View {
        TabView {
            ItemListView()
                .tabItem { Label("事项", systemImage: "checklist") }

            StatsView()
                .tabItem { Label("统计", systemImage: "chart.bar.fill") }

            LotteryView()
                .tabItem { Label("彩票", systemImage: "tickets.fill") }

            SettingsView(darkMode: $darkMode)
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
        }
        .tint(Color(hex: "#007AFF"))
        .task {
            await store.requestNotificationPermission()
        }
    }
}
