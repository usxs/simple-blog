import SwiftUI
import SimpleBlogKit

/// 内容模块中心：文章以外的模块（瞬间、评论、工具、状态、奇奇怪怪等）入口。
struct ModuleCenterView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            Section {
                ForEach(model.modules.filter { !$0.isPost }) { module in
                    NavigationLink {
                        ModuleItemsView(module: module)
                            .environmentObject(model)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: moduleSymbol(module.icon))
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 30, height: 30)
                                .background(Theme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(module.label)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(subtitle(for: module))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.textTertiary)
                            }

                            Spacer(minLength: 0)

                            if let count = module.count {
                                Text("\(count)")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Theme.textTertiary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Theme.surfaceMuted, in: Capsule())
                            }
                        }
                    }
                }
            } header: {
                Text("内容模块")
            } footer: {
                Text("文章在首页管理；其余模块支持查看、新建、编辑与删除。")
                    .font(.system(size: 12))
            }
        }
        .moduleListStyle()
        .navigationTitle("内容模块")
        .navigationBarTitleDisplayModeInline()
    }

    private func subtitle(for module: ContentModule) -> String {
        if module.isComment { return "审核、回复读者评论" }
        if module.isConfig { return "站点级配置项" }
        return "共 \(module.count ?? 0) 条内容"
    }
}

// MARK: - 模块条目列表

struct ModuleItemsView: View {
    let module: ContentModule

    @EnvironmentObject private var model: AppModel

    @State private var editing: ModuleItemBox?
    @State private var showComposer = false
    @State private var pendingDelete: JSONValue?
    @State private var errorText: String?

    private var items: [JSONValue] {
        model.moduleItems[module.key] ?? []
    }

    var body: some View {
        Group {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("暂无\(module.label)", systemImage: moduleSymbol(module.icon))
                } description: {
                    Text("点右上角的 + 新建一条。")
                }
            } else {
                List {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        Button {
                            editing = ModuleItemBox(item: item)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.itemTitle)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                if let identifier = item.itemIdentifier, !identifier.isEmpty {
                                    Text(identifier)
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.textTertiary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button(role: .destructive) {
                                pendingDelete = item
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(module.label)
        .navigationBarTitleDisplayModeInline()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showComposer = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建\(module.label)")
            }
        }
        .task {
            if model.moduleItems[module.key] == nil {
                await model.loadModule(module.key)
            }
        }
        .refreshable {
            await model.loadModule(module.key)
        }
        .sheet(isPresented: $showComposer) {
            ModuleItemEditorView(module: module, item: nil)
                .environmentObject(model)
        }
        .sheet(item: $editing) { box in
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
            Button("取消", role: .cancel) {
                pendingDelete = nil
            }
        } message: { item in
            Text("《\(item.itemTitle)》删除后无法恢复。")
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) { errorText = nil }
        } message: {
            Text(errorText ?? "")
        }
    }

    private func delete(_ item: JSONValue) async {
        guard let id = item.itemIdentifier, !id.isEmpty else {
            errorText = "这条内容没有可用的 id"
            return
        }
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

private struct ModuleItemBox: Identifiable {
    let id = UUID()
    let item: JSONValue
}

private extension View {
    @ViewBuilder
    func moduleListStyle() -> some View {
        #if os(iOS)
        self.listStyle(.insetGrouped)
        #else
        self.listStyle(.inset)
        #endif
    }
}
