import SwiftUI
import SimpleBlogKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            switch model.phase {
            case .launching:
                LaunchView()
            case .setup:
                ServerSetupView()
            case .login:
                LoginView()
            case .ready:
                MainView()
            }
        }
        .task {
            await model.bootstrap()
        }
        .animation(.easeInOut(duration: 0.2), value: model.phase)
    }
}

struct LaunchView: View {
    var body: some View {
        VStack(spacing: 20) {
            AvatarBadge(text: nil, size: 64)
            ProgressView()
                .controlSize(.regular)
            Text("正在连接…")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.pageBackground)
    }
}
