import SwiftUI
import SimpleBlogKit

/// 通用内容模块列表：瞬间 / 工具 / 状态 / 奇奇怪怪 等配置型模块。
struct ModuleFeedView: View {
    @EnvironmentObject private var model: AppModel
    let module: ContentModule

    @State private var editingItem: ModuleFeedBox?
    @State private var showCompose = false
    @State private var pendingDelete: JSONValue?
    @State private var errorText: String?

    private var items: [JSONValue] {
        model.moduleItems[module.key] ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(module.label)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button {
                    showCompose = true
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
            .padding(.top, 4)

            if items.isEmpty {
                ContentUnavailableView(
                    "还没有\(module.label)",
                    systemImage: moduleSymbol(module.icon ?? ""),
                    description: Text("点右上角的 + 新增一条。")
                )
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        card(item, index: index)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 24)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showCompose = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showCompose) {
            ModuleItemEditorView(module: module, item: nil)
                .environmentObject(model)
        }
        .sheet(item: $editingItem) { box in
            ModuleItemEditorView(module: module, item: box.item)
                .environmentObject(model)
        }
        .confirmationDialog(
            "删除这条\(module.label)？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            presenting: pendingDelete
        ) { item in
            Button("删除", role: .destructive) {
                Task { await delete(item) }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: { item in
            Text("「\(item.itemTitle)」删除后无法恢复。")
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
            if model.moduleItems[module.key] == nil {
                await model.loadModule(module.key)
            }
        }
        .refreshable {
            await model.loadModule(module.key)
        }
    }

    private func card(_ item: JSONValue, index: Int) -> some View {
        let object = item.objectValue ?? [:]
        let subtitle = summary(of: object)
        return Button {
            editingItem = ModuleFeedBox(item: item)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(item.itemTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 8) {
                    if let date = dateText(object) {
                        Text(date)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    if let tag = object["tag"]?.stringValue, !tag.isEmpty {
                        TagChip(text: tag)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                editingItem = ModuleFeedBox(item: item)
            } label: {
                Label("编辑", systemImage: "square.and.pencil")
            }
            Button(role: .destructive) {
                pendingDelete = item
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func summary(of object: [String: JSONValue]) -> String {
        let candidates = ["content", "desc", "note", "url"]
        for key in candidates {
            if let value = object[key]?.stringValue {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return ""
    }

    private func dateText(_ object: [String: JSONValue]) -> String? {
        if let mtime = object["mtime"]?.doubleValue {
            let date = Date(timeIntervalSince1970: mtime > 100_000_000_000 ? mtime / 1000 : mtime)
            return date.formatted(date: .abbreviated, time: .shortened)
        }
        return object["date"]?.stringValue
    }

    private func delete(_ item: JSONValue) async {
        guard let id = item.itemIdentifier else { return }
        do {
            try await model.deleteModuleItem(module: module.key, id: id)
            model.showToast("已删除")
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
        pendingDelete = nil
    }
}

struct ModuleFeedBox: Identifiable {
    let id = UUID()
    let item: JSONValue
}
