import SwiftUI
import SimpleBlogKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showLogoutConfirm = false
    @State private var isLoggingOut = false

    private var siteName: String {
        let name = model.site.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "简单博客" : name
    }

    var body: some View {
        List {
            Section("服务器") {
                LabeledContent("地址", value: model.serverDisplay)
                LabeledContent("站点", value: siteName)
                LabeledContent("账号", value: model.username.isEmpty ? "—" : model.username)
                if let version = model.backendVersion, !version.isEmpty {
                    LabeledContent("后端版本", value: version)
                }
            }

            Section("登录方式") {
                HStack(spacing: 10) {
                    Image(systemName: "person.badge.key")
                        .foregroundStyle(Theme.accent)
                    Text(model.passkeySupported ? "已启用通行密钥登录" : "通行密钥登录未启用")
                        .font(.subheadline)
                }
                Text(
                    model.passkeySupported
                        ? "登录页会打开后端的安全中转页，用系统保存的通行密钥确认后自动回到 App。"
                        : "当前后端版本还不支持 App 中转登录。升级后端后，登录页会出现通行密钥按钮。"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                Button("退出登录", role: .destructive) {
                    showLogoutConfirm = true
                }
                .disabled(isLoggingOut)
                Button("更换服务器") {
                    model.changeServer()
                }
            }

            Section("关于") {
                LabeledContent("App 版本", value: APIClient.appVersion)
                LabeledContent("会话存储", value: "钥匙串（仅本机）")
                LabeledContent("数据位置", value: "你自己的服务器")
            }
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayModeInline()
        .confirmationDialog("退出登录？", isPresented: $showLogoutConfirm) {
            Button("退出登录", role: .destructive) {
                logout()
            }
        } message: {
            Text("本机会清除保存的会话，服务器上的文章不受影响。")
        }
    }

    private func logout() {
        guard !isLoggingOut else { return }
        isLoggingOut = true
        Task {
            await model.logout()
            isLoggingOut = false
        }
    }
}
