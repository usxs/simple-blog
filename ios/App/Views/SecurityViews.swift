import SwiftUI
import SimpleBlogKit

// MARK: - 修改密码

struct ChangePasswordSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }
                Section("当前密码") {
                    SecureField("当前密码", text: $current)
                }
                Section {
                    SecureField("新密码（至少 8 位）", text: $newPassword)
                    SecureField("再次输入新密码", text: $confirm)
                } header: {
                    Text("新密码")
                } footer: {
                    Text("修改后其他设备的登录会失效，本机自动续期。")
                }
            }
            .navigationTitle("修改密码")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving { ProgressView() } else { Text("保存") }
                    }
                    .disabled(!canSave || isSaving)
                }
            }
        }
    }

    private var canSave: Bool {
        !current.isEmpty && newPassword.count >= 8 && newPassword == confirm
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        do {
            try await model.changePassword(current: current, new: newPassword)
            model.showToast("密码已更新")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 修改用户名

struct ChangeUsernameSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var username = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }
                Section("新用户名") {
                    TextField("用户名", text: $username)
                        .noAutocapitalization()
                        .autocorrectionDisabled()
                }
                Section("校验") {
                    SecureField("当前密码", text: $password)
                }
            }
            .navigationTitle("修改用户名")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving { ProgressView() } else { Text("保存") }
                    }
                    .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty || isSaving)
                }
            }
            .onAppear { username = model.username }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        do {
            try await model.changeUsername(password: password, newUsername: username.trimmingCharacters(in: .whitespaces))
            model.showToast("用户名已更新")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 两步验证

struct TotpSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var step: Step = .password
    @State private var password = ""
    @State private var code = ""
    @State private var setup: TotpSetup?
    @State private var backupCodes: [String] = []
    @State private var isWorking = false
    @State private var errorMessage: String?

    private enum Step {
        case password
        case confirmEnable
        case showBackupCodes
    }

    private var enabling: Bool { !model.totpEnabled }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }

                switch step {
                case .password:
                    Section("当前状态") {
                        LabeledContent("两步验证", value: model.totpEnabled ? "已开启" : "未开启")
                    }
                    Section {
                        SecureField("当前密码", text: $password)
                    } footer: {
                        Text(enabling ? "验证密码后生成绑定密钥。" : "关闭两步验证需要验证当前密码。")
                    }
                    if enabling {
                        Button {
                            Task { await startSetup() }
                        } label: {
                            if isWorking { ProgressView() } else { Text("生成绑定密钥") }
                        }
                        .disabled(password.isEmpty || isWorking)
                    } else {
                        Button(role: .destructive) {
                            Task { await disable() }
                        } label: {
                            if isWorking { ProgressView() } else { Text("关闭两步验证") }
                        }
                        .disabled(password.isEmpty || isWorking)
                    }

                case .confirmEnable:
                    if let setup {
                        Section("1. 添加到验证器") {
                            LabeledContent("密钥", value: setup.secret ?? "")
                            Button {
                                UIPasteboardSupport.copy(setup.secret ?? "")
                                model.showToast("密钥已复制")
                            } label: {
                                Label("复制密钥", systemImage: "doc.on.doc")
                            }
                            if let otpauth = setup.otpauth, let url = URL(string: otpauth) {
                                ShareLink(item: url) {
                                    Label("分享 otpauth 链接", systemImage: "square.and.arrow.up")
                                }
                            }
                        }
                        Section("2. 输入 6 位验证码") {
                            TextField("验证码", text: $code)
                                .otpKeyboard()
                        }
                        Button {
                            Task { await enable() }
                        } label: {
                            if isWorking { ProgressView() } else { Text("开启并生成备份码") }
                        }
                        .disabled(code.count < 6 || isWorking)
                    }

                case .showBackupCodes:
                    Section {
                        Text("请离线保存以下备份码，每个只能使用一次。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        ForEach(backupCodes, id: \.self) { item in
                            Text(item)
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                    .textSelection(.enabled)
                    Button {
                        UIPasteboardSupport.copy(backupCodes.joined(separator: "\n"))
                        model.showToast("备份码已复制")
                    } label: {
                        Label("复制全部", systemImage: "doc.on.doc")
                    }
                }
            }
            .navigationTitle("两步验证")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        Task {
                            await model.loadSecurity()
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private func startSetup() async {
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            setup = try await model.totpSetup(password: password)
            step = .confirmEnable
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func enable() async {
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            backupCodes = try await model.totpEnable(code: code)
            step = .showBackupCodes
            model.showToast("两步验证已开启")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func disable() async {
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            try await model.totpDisable(password: password)
            model.showToast("两步验证已关闭")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 备份码

struct BackupCodesSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var codes: [String] = []
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }
                Section {
                    SecureField("当前密码", text: $password)
                    Button {
                        Task { await generate() }
                    } label: {
                        if isWorking { ProgressView() } else { Text(codes.isEmpty ? "生成备份码" : "重新生成") }
                    }
                    .disabled(password.isEmpty || isWorking)
                } footer: {
                    Text("重新生成后旧备份码立即失效。")
                }

                if !codes.isEmpty {
                    Section {
                        ForEach(codes, id: \.self) { item in
                            Text(item)
                                .font(.system(.body, design: .monospaced))
                        }
                    } header: {
                        Text("备份码")
                    } footer: {
                        Text("每个备份码只能使用一次。")
                    }
                    .textSelection(.enabled)

                    Section {
                        Button {
                            UIPasteboardSupport.copy(codes.joined(separator: "\n"))
                            model.showToast("备份码已复制")
                        } label: {
                            Label("复制全部", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
            .navigationTitle("备份码")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        Task {
                            await model.loadSecurity()
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private func generate() async {
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            codes = try await model.regenerateBackupCodes(password: password)
            model.showToast("已生成新的备份码")
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 通行密钥

struct PasskeysView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var deleting: PasskeyInfo?
    @State private var password = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if model.passkeys.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Image(systemName: "person.badge.key")
                                .font(.system(size: 30, weight: .light))
                                .foregroundStyle(Theme.accent)
                            Text("还没有登记通行密钥")
                                .font(.headline)
                            Text("可在网页端「安全设置」中登记，登记后可用于本机快速登录。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                    }
                } else {
                    Section {
                        ForEach(model.passkeys) { passkey in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(passkey.displayName)
                                    .font(.body.weight(.medium))
                                if let created = passkey.createdAt {
                                    Text("登记于 " + shortDate(fromMilliseconds: created))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if let used = passkey.lastUsedAt {
                                    Text("最近使用 " + shortDate(fromMilliseconds: used))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    deleting = passkey
                                    password = ""
                                } label: {
                                    Label("移除", systemImage: "trash")
                                }
                            }
                        }
                    } footer: {
                        Text("左滑可移除。移除后该密钥将无法再用于登录。")
                    }
                }
            }
            .navigationTitle("通行密钥")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .alert("移除通行密钥", isPresented: Binding(
                get: { deleting != nil },
                set: { if !$0 { deleting = nil } }
            )) {
                SecureField("当前密码", text: $password)
                Button("移除", role: .destructive) {
                    Task { await remove() }
                }
                Button("取消", role: .cancel) { deleting = nil }
            } message: {
                Text(deleting?.displayName ?? "")
            }
            .refreshable {
                await model.loadSecurity()
            }
            .task {
                await model.loadSecurity()
            }
        }
    }

    private func remove() async {
        guard let passkey = deleting else { return }
        do {
            try await model.deletePasskey(passkey, password: password)
            model.showToast("已移除通行密钥")
            await model.loadSecurity()
        } catch {
            errorMessage = error.localizedDescription
            model.handle(error)
        }
        deleting = nil
    }
}

// MARK: - 登录设备

struct SessionsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var renaming: SessionInfo?
    @State private var newLabel = ""
    @State private var showRevokeOthers = false
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var online: [SessionInfo] {
        model.sessions?.sessions ?? []
    }

    private var history: [SessionInfo] {
        model.sessions?.history ?? []
    }

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }

                Section {
                    ForEach(online) { session in
                        sessionRow(session)
                    }
                } header: {
                    Text("在线设备")
                } footer: {
                    Text("下线后该设备需要重新登录。")
                }

                if !history.isEmpty {
                    Section("最近登录") {
                        ForEach(history.prefix(12)) { session in
                            HStack(spacing: 10) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(.tertiary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.deviceLabel)
                                        .font(.subheadline)
                                    HStack(spacing: 6) {
                                        if let ip = session.ip { Text(ip) }
                                        if let seen = session.lastSeenAt {
                                            Text(shortDate(fromMilliseconds: seen))
                                        }
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("登录设备")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("下线其他设备") {
                        showRevokeOthers = true
                    }
                    .disabled(online.count <= 1 || isWorking)
                }
            }
            .refreshable { await model.loadSecurity() }
            .task { await model.loadSecurity() }
            .confirmationDialog("下线其他所有设备？", isPresented: $showRevokeOthers, titleVisibility: .visible) {
                Button("下线其他设备", role: .destructive) {
                    Task { await revokeOthers() }
                }
                Button("取消", role: .cancel) {}
            }
            .alert("重命名设备", isPresented: Binding(
                get: { renaming != nil },
                set: { if !$0 { renaming = nil } }
            )) {
                TextField("设备名称", text: $newLabel)
                Button("保存") {
                    Task { await rename() }
                }
                Button("取消", role: .cancel) { renaming = nil }
            } message: {
                Text(renaming?.deviceLabel ?? "")
            }
        }
    }

    private func sessionRow(_ session: SessionInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol(for: session.device?.type))
                    .foregroundStyle(Theme.accent)
                Text(session.deviceLabel)
                    .font(.subheadline.weight(.medium))
                if session.isCurrent {
                    StatusPill(text: "本机", tone: .success)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if let ip = session.ip {
                    Text(ip)
                }
                if let seen = session.lastSeenAt {
                    Text("最近活跃 " + shortDate(fromMilliseconds: seen))
                }
                if let status = session.status, status != "active" {
                    Text(status)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing) {
            if !session.isCurrent {
                Button(role: .destructive) {
                    Task { await revoke(session) }
                } label: {
                    Label("下线", systemImage: "xmark.circle")
                }
                Button {
                    renaming = session
                    newLabel = session.label ?? ""
                } label: {
                    Label("重命名", systemImage: "pencil")
                }
                .tint(Theme.accent)

                Menu {
                    Button("封禁 IP") {
                        Task { await block(session, scope: "ip") }
                    }
                    Button("封禁设备") {
                        Task { await block(session, scope: "device") }
                    }
                    Button("同时封禁") {
                        Task { await block(session, scope: "both") }
                    }
                } label: {
                    Label("封禁", systemImage: "hand.raised")
                }
                .tint(.orange)
            }
        }
        .contextMenu {
            if !session.isCurrent {
                Button("下线") {
                    Task { await revoke(session) }
                }
                Button("重命名") {
                    renaming = session
                    newLabel = session.label ?? ""
                }
            }
        }
    }

    private func symbol(for type: String?) -> String {
        switch type {
        case "phone": return "iphone"
        case "tablet": return "ipad"
        case "desktop": return "desktopcomputer"
        default: return "laptopcomputer"
        }
    }

    private func revoke(_ session: SessionInfo) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await model.revokeSession(session)
            model.showToast("已下线该设备")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func revokeOthers() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let count = try await model.revokeOtherSessions()
            model.showToast("已下线 \(count) 台设备")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func rename() async {
        guard let session = renaming else { return }
        let label = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = nil
        do {
            try await model.renameSession(session, label: label)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func block(_ session: SessionInfo, scope: String) async {
        do {
            try await model.blockSession(session, scope: scope, note: "App 安全中心操作")
            model.showToast("已加入封禁列表")
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 工具

private func shortDate(fromMilliseconds value: Double) -> String {
    let date = Date(timeIntervalSince1970: value > 100_000_000_000 ? value / 1000 : value)
    return date.formatted(date: .abbreviated, time: .shortened)
}

enum UIPasteboardSupport {
    static func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}
