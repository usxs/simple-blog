import SwiftUI
import SimpleBlogKit

/// 友链管理：全部 / 待审核 / 已上线 / 已驳回，支持新建、编辑、通过、驳回、删除。
struct LinksView: View {
    @EnvironmentObject private var model: AppModel

    @State private var filter: LinkFilter = .all
    @State private var searchText = ""
    @State private var editingLink: LinkItem?
    @State private var showNewLink = false
    @State private var pendingDelete: LinkItem?
    @State private var rejectingLink: LinkItem?
    @State private var rejectReason = ""
    @State private var errorText: String?

    enum LinkFilter: String, CaseIterable, Identifiable {
        case all, pending, approved, rejected
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "全部"
            case .pending: return "待审核"
            case .approved: return "已上线"
            case .rejected: return "已驳回"
            }
        }
        func matches(_ item: LinkItem) -> Bool {
            switch self {
            case .all: return true
            case .pending: return item.isPending
            case .approved: return item.status == "approved"
            case .rejected: return item.status == "rejected"
            }
        }
    }

    private var filtered: [LinkItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.links.filter { item in
            guard filter.matches(item) else { return false }
            guard !query.isEmpty else { return true }
            return (item.name ?? "").localizedCaseInsensitiveContains(query)
                || (item.url ?? "").localizedCaseInsensitiveContains(query)
                || (item.note ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private func count(_ filter: LinkFilter) -> Int {
        model.links.filter { filter.matches($0) }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Picker("状态", selection: $filter) {
                    ForEach(LinkFilter.allCases) { item in
                        Text("\(item.title) \(count(item))").tag(item)
                    }
                }
                .pickerStyle(.segmented)

                Button {
                    showNewLink = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Theme.accent, in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Theme.textTertiary)
                TextField("搜索名称、网址或备注", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Theme.surfaceMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 20)

            if filtered.isEmpty {
                ContentUnavailableView(
                    filter == .all ? "还没有友链" : "没有\(filter.title)的友链",
                    systemImage: "link",
                    description: Text("点右上角 + 新建一条友链。")
                )
                .frame(maxWidth: .infinity, minHeight: 260)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filtered) { link in
                        LinkRow(
                            link: link,
                            onEdit: { editingLink = link },
                            onApprove: { review(link, approve: true) },
                            onReject: {
                                rejectingLink = link
                                rejectReason = ""
                            },
                            onDelete: { pendingDelete = link }
                        )
                        .padding(.horizontal, 20)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                pendingDelete = link
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showNewLink = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showNewLink) {
            LinkEditor(link: nil) { name, url, icon, note, email in
                try await model.createLink(name: name, url: url, icon: icon, note: note, email: email)
                model.showToast("友链已添加")
            }
            .environmentObject(model)
        }
        .sheet(item: $editingLink) { link in
            LinkEditor(link: link) { name, url, icon, note, email in
                var patch: [String: JSONValue] = [
                    "name": .string(name),
                    "url": .string(url),
                ]
                patch["icon"] = icon.isEmpty ? .null : .string(icon)
                patch["note"] = note.isEmpty ? .null : .string(note)
                patch["email"] = email.isEmpty ? .null : .string(email)
                try await model.updateLink(id: link.id, patch: patch)
                model.showToast("友链已更新")
            }
            .environmentObject(model)
        }
        .confirmationDialog(
            "删除这条友链？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { link in
            Button("删除", role: .destructive) {
                Task { await delete(link) }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: { link in
            Text("「\(link.displayName)」删除后无法恢复。")
        }
        .alert(
            "驳回原因",
            isPresented: Binding(
                get: { rejectingLink != nil },
                set: { if !$0 { rejectingLink = nil } }
            )
        ) {
            TextField("可选，会随邮件通知对方", text: $rejectReason)
            Button("驳回", role: .destructive) {
                if let link = rejectingLink {
                    review(link, approve: false)
                }
                rejectingLink = nil
            }
            Button("取消", role: .cancel) { rejectingLink = nil }
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
        .task {
            if model.links.isEmpty {
                await model.loadLinks()
            }
        }
        .refreshable {
            await model.loadLinks()
        }
    }

    private func review(_ link: LinkItem, approve: Bool) {
        Task {
            do {
                try await model.reviewLink(
                    link,
                    approve: approve,
                    rejectReason: approve ? nil : rejectReason
                )
                Haptics.success()
                model.showToast(approve ? "已通过" : "已驳回")
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func delete(_ link: LinkItem) async {
        do {
            try await model.deleteLink(link)
            model.showToast("已删除")
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
        pendingDelete = nil
    }
}

// MARK: - 行

private struct LinkRow: View {
    let link: LinkItem
    let onEdit: () -> Void
    let onApprove: () -> Void
    let onReject: () -> Void
    let onDelete: () -> Void

    private var tone: StatusTone {
        switch link.status ?? "pending" {
        case "approved": return .success
        case "rejected": return .danger
        default: return .warning
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                AvatarView(text: link.initial ?? link.displayName, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(link.displayName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        StatusPill(text: link.statusText, tone: tone)
                    }
                    if let url = link.url, !url.isEmpty {
                        Text(url)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            if let note = link.note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
            }

            HStack(spacing: 8) {
                if let createdAt = link.createdAt {
                    Text("提交于 \(shortLinkDate(createdAt))")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                }
                if let email = link.email, !email.isEmpty {
                    Text("· \(email)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                if link.isPending {
                    Button("通过", action: onApprove)
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.success)
                        .controlSize(.small)
                    Button("驳回", action: onReject)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                Button("编辑", action: onEdit)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
    }
}

// MARK: - 编辑器

struct LinkEditor: View {
    @Environment(\.dismiss) private var dismiss
    let link: LinkItem?
    let onSave: (String, String, String, String, String) async throws -> Void

    @State private var name: String
    @State private var url: String
    @State private var icon: String
    @State private var note: String
    @State private var email: String
    @State private var isSaving = false
    @State private var errorText: String?

    init(link: LinkItem?, onSave: @escaping (String, String, String, String, String) async throws -> Void) {
        self.link = link
        self.onSave = onSave
        _name = State(initialValue: link?.name ?? "")
        _url = State(initialValue: link?.url ?? "")
        _icon = State(initialValue: link?.icon ?? "")
        _note = State(initialValue: link?.note ?? "")
        _email = State(initialValue: link?.email ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("站点名称", text: $name)
                    TextField("https://example.com", text: $url)
                        .urlKeyboard()
                        .noAutocapitalization()
                    TextField("图标地址（可选）", text: $icon)
                        .urlKeyboard()
                        .noAutocapitalization()
                    TextField("一句话介绍（可选）", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("联系邮箱（可选）", text: $email)
                        .urlKeyboard()
                        .noAutocapitalization()
                } footer: {
                    Text("新建的友链会直接上线；申请中的友链会显示在「待审核」。")
                }
                if let errorText {
                    Section {
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(Theme.danger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(link == nil ? "新建友链" : "编辑友链")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("保存")
                        }
                    }
                    .disabled(isSaving || name.trimmingCharacters(in: .whitespaces).isEmpty || url.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await onSave(
                name.trimmingCharacters(in: .whitespaces),
                url.trimmingCharacters(in: .whitespaces),
                icon.trimmingCharacters(in: .whitespaces),
                note.trimmingCharacters(in: .whitespaces),
                email.trimmingCharacters(in: .whitespaces)
            )
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private func shortLinkDate(_ milliseconds: Double) -> String {
    let date = Date(timeIntervalSince1970: milliseconds / 1000)
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
}
