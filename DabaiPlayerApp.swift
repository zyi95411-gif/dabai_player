import SwiftUI

@main
struct DabaiPlayerApp: App {
    @StateObject private var store = SubscriptionStore()
    @StateObject private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(downloads)
                .preferredColorScheme(.dark)
                .onAppear { store.loadBuiltInIfNeeded() }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var store: SubscriptionStore
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("首页", systemImage: "house.fill") }
            LiveView()
                .tabItem { Label("直播", systemImage: "tv.fill") }
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            SourcesView()
                .tabItem { Label("订阅源", systemImage: "list.bullet.rectangle") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
        }
    }
}
