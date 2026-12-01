import SwiftUI
import SimpleBlogKit

struct ServerSetupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var address = ""
    @State private var isConnecting = false
    @State private var error: String?
    @FocusState private var addressFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ScreenHeader(
                        title: "连接你的博客",
                        subtitle: "填写后端域名，用账户密码或通行密钥登录",
                        avatar: nil
                    )
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 16) {
                        FormField(
                            title: "后端地址",
                            hint: "例如 https://blog.example.com。HTTP 仅建议在局域网或测试环境使用。"
                        ) {
                            TextField("https://", text: $address)
                                .textFieldStyle(.plain)
                                .focused($addressFocused)
                                .autocorrectionDisabled()
                                .onSubmit(connect)
                        }

                        PrimaryButton(
                            title: "连接服务器",
                            systemImage: "arrow.right",
                            isLoading: isConnecting,
                            action: connect
                        )
                    }

                    if let error {
                        ErrorBanner(message: error)
                    }

                    if !model.recentServers.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("最近使用")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(model.recentServers, id: \.self) { item in
                                Button {
                                    address = item
                                    connect()
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .foregroundStyle(.secondary)
                                        Text(item)
                                            .font(.callout)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Spacer(minLength: 24)

                    VStack(alignment: .leading, spacing: 6) {
                        Label("数据只保存在你自己的服务器上", systemImage: "lock.shield")
                        Label("通行密钥登录需要后端 v3.2 或更高版本", systemImage: "key.horizontal")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .background(Theme.pageBackground)
            .navigationTitle("简单博客")
            .navigationBarTitleDisplayModeInline()
        }
        .onAppear {
            if address.isEmpty {
                address = model.recentServers.first ?? ""
                addressFocused = address.isEmpty
            }
        }
    }

    private func connect() {
        guard !isConnecting else { return }
        let raw = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            error = "请填写后端地址"
            addressFocused = true
            return
        }
        error = nil
        isConnecting = true
        addressFocused = false
        Task {
            do {
                try await model.connect(rawAddress: raw)
            } catch {
                self.error = error.localizedDescription
            }
            isConnecting = false
        }
    }
}

extension View {
    /// `navigationBarTitleDisplayMode` 只在 iOS 存在。
    @ViewBuilder
    func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}
