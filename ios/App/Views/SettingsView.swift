import SwiftUI
import SimpleBlogKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var showSiteEditor = false
    @State private var showPassword = false
    @State private var showUsername = false
    @State private var showTotp = false
    @State private var showBackupCodes = false
    @State private var showPasskeys = false
    @State private var showSessions = false
    @State private var confirmLogout = false
    @State private var confirmChangeServer = false

    var body: some View {
        NavigationStack {
            List {
                Section("站点") {
                    Button {
                        showSiteEditor = true
                    } label: {
                        HStack(spacing: 12) {
                            AvatarBadge(text: model.site.avatarText ?? model.site.name, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.site.name ?? model.site.title ?? "简单博客")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(model.site.subtitle ?? "编辑站点信息")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }

                Section {
                    ForEach(model.siteModuleEntries) { entry in
                        Toggle(isOn: Binding(
                            get: { entry.module.enabled ?? true },
                            set: { value in
                                Task { await setModule(entry.key, enabled: value) }
                            }
                        )) {
                            Label {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.module.name ?? model.siteModuleTitle(entry.key))
                                    Text(countText(for: entry.key))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: model.siteModuleIcon(entry.key))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    NavigationLink {
                        ModuleCenterView()
                            .environmentObject(model)
                    } label: {
                        Label("管理内容模块", systemImage: "square.grid.2x2")
                    }
                } header: {
                    Text("首页模块")
                } footer: {
                    Text("这里的数量与站点实际内容同步；关闭后该模块不会出现在站点导航中，「管理内容模块」可编辑文章以外的内容。")
                }

                Section("账号与安全") {
                    Button { showPassword = true } label: {
                        Label("修改密码", systemImage: "key")
                    }
                    Button { showUsername = true } label: {
                        Label("修改用户名", systemImage: "person.text.rectangle")
                    }
                    Button { showTotp = true } label: {
                        HStack {
                            Label("两步验证", systemImage: "lock.shield")
                            Spacer()
                            Text(model.totpEnabled ? "已开启" : "未开启")
                                .font(.caption)
                                .foregroundStyle(model.totpEnabled ? .green : .secondary)
                        }
                    }
                    Button { showBackupCodes = true } label: {
                        Label("备份码", systemImage: "list.number")
                    }
                    Button { showPasskeys = true } label: {
                        HStack {
                            Label("通行密钥", systemImage: "person.badge.key")
                            Spacer()
                            Text("\(model.passkeys.count) 个")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button { showSessions = true } label: {
                        HStack {
                            Label("登录设备", systemImage: "laptopcomputer.and.iphone")
                            Spacer()
                            Text("\(model.sessions?.sessions?.count ?? 0) 台在线")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Section("服务器") {
                    LabeledContent("地址", value: model.serverDisplay)
                    if let version = model.backendVersion {
                        LabeledContent("后端版本", value: version)
                    }
                    LabeledContent("登录账号", value: model.username)
                    Button {
                        confirmChangeServer = true
                    } label: {
                        Label("更换服务器", systemImage: "network")
                    }
                    Button(role: .destructive) {
                        confirmLogout = true
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
                .buttonStyle(.plain)

                Section("关于") {
                    LabeledContent("App 版本", value: APIClient.appVersion)
                    Text("内容直接保存到你的博客后端；密码与登录态只保存在本机钥匙串。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                await model.loadSecurity()
                await model.loadModules()
                if model.links.isEmpty { await model.loadLinks() }
                if model.probeInfo == nil { await model.loadProbe() }
            }
            .sheet(isPresented: $showSiteEditor) {
                SiteEditorView()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showPassword) {
                ChangePasswordSheet()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showUsername) {
                ChangeUsernameSheet()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showTotp) {
                TotpSheet()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showBackupCodes) {
                BackupCodesSheet()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showPasskeys) {
                PasskeysView()
                    .environmentObject(model)
            }
            .sheet(isPresented: $showSessions) {
                SessionsView()
                    .environmentObject(model)
            }
            .confirmationDialog("退出登录？", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("退出登录", role: .destructive) {
                    Task {
                        await model.logout()
                        dismiss()
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("退出后需要重新输入密码或使用通行密钥登录。")
            }
            .confirmationDialog("更换服务器？", isPresented: $confirmChangeServer, titleVisibility: .visible) {
                Button("更换服务器", role: .destructive) {
                    model.changeServer()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("当前服务器会从 App 中移除，本地内容缓存不会保留。")
            }
        }
    }

    private func setModule(_ key: String, enabled: Bool) async {
        var modules = model.site.modules ?? [:]
        var module = modules[key] ?? SiteModule()
        module.enabled = enabled
        modules[key] = module
        var site = model.site
        site.modules = modules
        do {
            try await model.saveSite(site)
            await model.loadModules()
        } catch {
            model.handle(error)
        }
    }

    private func countText(for key: String) -> String {
        if key == "home" { return "站点首页" }
        if key == "probe", model.probeInfo?.enabled == false { return "未启用" }
        guard let count = model.moduleCount(for: key) else { return "— 项" }
        return "\(count) 项"
    }
}

// MARK: - 站点编辑

struct SiteEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var draft = SiteInfo()
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }
                Section("基本信息") {
                    LabeledContent("站点名") {
                        TextField("简单博客", text: Binding(
                            get: { draft.name ?? "" },
                            set: { draft.name = $0 }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("标题") {
                        TextField("标题", text: Binding(
                            get: { draft.title ?? "" },
                            set: { draft.title = $0 }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("副标题") {
                        TextField("副标题", text: Binding(
                            get: { draft.subtitle ?? "" },
                            set: { draft.subtitle = $0 }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("头像文字") {
                        TextField("简", text: Binding(
                            get: { draft.avatarText ?? "" },
                            set: { draft.avatarText = $0 }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                }
                Section("页脚") {
                    LabeledContent("版权") {
                        Toggle("", isOn: Binding(
                            get: { draft.footer?.copyright ?? true },
                            set: { value in
                                var footer = draft.footer ?? SiteFooter()
                                footer.copyright = value
                                draft.footer = footer
                            }
                        ))
                        .labelsHidden()
                    }
                    footerField("备案号", key: \.icpText)
                    footerField("公安备案", key: \.policeText)
                    footerField("等保备案", key: \.moeText)
                    footerField("自定义", key: \.extra)
                }
                Section("社交链接") {
                    socialField("GitHub", key: \.github)
                    socialField("X", key: \.x)
                    socialField("Telegram", key: \.telegram)
                    socialField("Email", key: \.email)
                }
            }
            .navigationTitle("站点设置")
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
                    .disabled(isSaving)
                }
            }
            .onAppear { draft = model.site }
        }
    }

    private func footerField(_ label: String, key: WritableKeyPath<SiteFooter, String?>) -> some View {
        LabeledContent(label) {
            TextField(label, text: Binding(
                get: { draft.footer?[keyPath: key] ?? "" },
                set: { value in
                    var footer = draft.footer ?? SiteFooter()
                    footer[keyPath: key] = value.isEmpty ? nil : value
                    draft.footer = footer
                }
            ))
            .multilineTextAlignment(.trailing)
        }
    }

    private func socialField(_ label: String, key: WritableKeyPath<SiteSocials, String?>) -> some View {
        LabeledContent(label) {
            TextField(label, text: Binding(
                get: { draft.socials?[keyPath: key] ?? "" },
                set: { value in
                    var socials = draft.socials ?? SiteSocials()
                    socials[keyPath: key] = value.isEmpty ? nil : value
                    draft.socials = socials
                }
            ))
            .multilineTextAlignment(.trailing)
            .noAutocapitalization()
            .autocorrectionDisabled()
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await model.saveSite(draft)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
