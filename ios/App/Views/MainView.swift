import SwiftUI
import SimpleBlogKit

struct MainView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView {
            NavigationStack {
                PostListView()
            }
            .tabItem {
                Label("文章", systemImage: "doc.text")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("设置", systemImage: "gearshape")
            }
        }
        .tint(Theme.accent)
    }
}
