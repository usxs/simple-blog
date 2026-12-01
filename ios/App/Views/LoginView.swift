import SwiftUI
import SimpleBlogKit

struct LoginView: View {
    @EnvironmentObject private var model: AppModel
    @State private var username = ""
    @State private var password = ""
    @State private var totpCode = ""
    @State private var needTotp = false
    @State private var isBusy = false
    @State private var passkeyBusy = false
    @State private var error: String?
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case username
        case password
        case totp
    }

    private var siteName: String {
        let name = model.site.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "简单博客" : name
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ScreenHeader(
                        title: siteName,
                        subtitle: "登录以查看和书写文章",
                        avatar: model.site.avatarText
                    )
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 14) {
                        FormField(title: "用户名") {
                            TextField("用户名", text: $username)
                                .textFieldStyle(.plain)
                                .focused($focus, equals: .username)
                                .autocorrectionDisabled()
                        }

                        FormField(title: "密码") {
                            SecureField("密码", text: $password)
                                .textFieldStyle(.plain)
                                .focused($focus, equals: .password)
                                .onSubmit(submit)
                        }

                        if needTotp {
                            FormField(title: "两步验证码", hint: "输入验证器 App 里的 6 位数字，或备份码。") {
                                TextField("000000", text: $totpCode)
                                    .textFieldStyle(.plain)
                                    .focused($focus, equals: .totp)
                                    .onSubmit(submit)
                            }
                        }

                        PrimaryButton(
                            title: needTotp ? "验证并登录" : "登录",
                            systemImage: "arrow.right.circle",
                            isLoading: isBusy,
                            action: submit
                        )

                        if model.passkeySupported {
                            SecondaryButton(
                                title: passkeyBusy ? "正在打开…" : "使用通行密钥登录",
                                systemImage: "person.badge.key",
                                action: loginWithPasskey
                            )
                            .disabled(passkeyBusy || isBusy)
                        }
                    }

                    if let error {
                        ErrorBanner(message: error)
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "server.rack")
                        Text(model.serverDisplay)
                            .lineLimit(1)
                        Spacer()
                        Button("更换服务器") {
                            model.changeServer()
                        }
                        .font(.footnote)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .background(Theme.pageBackground)
            .navigationTitle("登录")
            .navigationBarTitleDisplayModeInline()
        }
        .onAppear {
            username = model.username
            focus = username.isEmpty ? .username : .password
        }
    }

    private func submit() {
        guard !isBusy else { return }
        guard !username.trimmingCharacters(in: .whitespaces).isEmpty else {
            error = "请填写用户名"
            return
        }
        guard !password.isEmpty else {
            error = "请填写密码"
            return
        }
        error = nil
        isBusy = true
        let code = totpCode.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                try await model.login(
                    username: username.trimmingCharacters(in: .whitespaces),
                    password: password,
                    totpCode: code.isEmpty ? nil : code
                )
            } catch {
                if let apiError = error as? APIError, apiError.needTotp {
                    needTotp = true
                    self.error = "该账号开启了两步验证，请输入验证码"
                    focus = .totp
                } else if let apiError = error as? APIError {
                    self.error = apiError.message
                } else {
                    self.error = error.localizedDescription
                }
            }
            isBusy = false
        }
    }

    private func loginWithPasskey() {
        guard !passkeyBusy else { return }
        error = nil
        passkeyBusy = true
        Task {
            do {
                try await model.loginWithPasskey()
            } catch {
                if let apiError = error as? APIError {
                    self.error = apiError.message
                } else {
                    self.error = error.localizedDescription
                }
            }
            passkeyBusy = false
        }
    }
}
