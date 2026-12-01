import SwiftUI
import SimpleBlogKit

/// 按后端模块元数据动态生成的编辑器：工具 / 状态 / 奇奇怪怪 / 瞬间等。
struct ModuleItemEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let module: ContentModule
    let item: JSONValue?

    @State private var values: [String: String] = [:]
    @State private var bools: [String: Bool] = [:]
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var showDeleteConfirm = false

    private var fields: [ModuleField] {
        if let fields = module.fields, !fields.isEmpty { return fields }
        // 老版本后端没有字段描述时的兜底。
        return [
            ModuleField(key: "title", label: "标题", type: "text", required: true),
            ModuleField(key: "content", label: "内容", type: "markdown"),
            ModuleField(key: "url", label: "链接", type: "url"),
            ModuleField(key: "desc", label: "描述", type: "textarea"),
        ]
    }

    private var isEditing: Bool { item?.itemIdentifier != nil }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        ErrorBanner(message: errorMessage)
                    }
                }

                Section {
                    ForEach(fields, id: \.key) { field in
                        fieldView(field)
                    }
                }

                if isEditing, let id = item?.itemIdentifier {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("删除这条\(module.label)", systemImage: "trash")
                        }
                    } footer: {
                        Text("ID：\(id)")
                    }
                }
            }
            .navigationTitle(isEditing ? "编辑\(module.label)" : "新增\(module.label)")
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
                    .disabled(isSaving)
                }
            }
            .confirmationDialog("确定删除？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    Task { await deleteItem() }
                }
                Button("取消", role: .cancel) {}
            }
            .onAppear(perform: loadValues)
            .interactiveDismissDisabled(isSaving)
        }
    }

    @ViewBuilder
    private func fieldView(_ field: ModuleField) -> some View {
        switch field.type {
        case "bool":
            Toggle(field.label, isOn: Binding(
                get: { bools[field.key] ?? false },
                set: { bools[field.key] = $0 }
            ))
        case "markdown", "textarea":
            VStack(alignment: .leading, spacing: 6) {
                Text(field.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: Binding(
                    get: { values[field.key] ?? "" },
                    set: { values[field.key] = $0 }
                ))
                .frame(minHeight: field.type == "markdown" ? 180 : 90)
                .font(.body.monospaced())
                .scrollContentBackground(.hidden)
            }
        case "date":
            HStack {
                Text(field.label)
                Spacer()
                TextField("2026-01-01", text: Binding(
                    get: { values[field.key] ?? "" },
                    set: { values[field.key] = $0 }
                ))
                .multilineTextAlignment(.trailing)
                .numericKeyboard()
            }
        case "url":
            VStack(alignment: .leading, spacing: 6) {
                Text(field.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(field.placeholder ?? "https://", text: Binding(
                    get: { values[field.key] ?? "" },
                    set: { values[field.key] = $0 }
                ))
                .urlKeyboard()
                .noAutocapitalization()
                .autocorrectionDisabled()
            }
        case "number":
            HStack {
                Text(field.label)
                Spacer()
                TextField(field.placeholder ?? "0", text: Binding(
                    get: { values[field.key] ?? "" },
                    set: { values[field.key] = $0 }
                ))
                .multilineTextAlignment(.trailing)
                .decimalKeyboard()
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Text(field.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(field.placeholder ?? "", text: Binding(
                    get: { values[field.key] ?? "" },
                    set: { values[field.key] = $0 }
                ))
                .noAutocapitalization()
                .autocorrectionDisabled()
            }
        }
    }

    private func loadValues() {
        guard values.isEmpty, bools.isEmpty else { return }
        let object = item?.objectValue ?? [:]
        for field in fields {
            if field.type == "bool" {
                bools[field.key] = object[field.key]?.boolValue ?? false
            } else {
                values[field.key] = object[field.key]?.stringValue ?? ""
            }
        }
    }

    private func save() async {
        for field in fields where (field.required ?? false) {
            if field.type != "bool", (values[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errorMessage = "请填写\(field.label)"
                return
            }
        }

        var payload = item?.objectValue ?? [:]
        for field in fields {
            switch field.type {
            case "bool":
                payload[field.key] = .bool(bools[field.key] ?? false)
            case "number":
                if let number = Double(values[field.key] ?? "") {
                    payload[field.key] = .number(number)
                } else if (values[field.key] ?? "").isEmpty {
                    payload[field.key] = .null
                }
            default:
                let text = (values[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                payload[field.key] = text.isEmpty ? .null : .string(text)
            }
        }

        isSaving = true
        defer { isSaving = false }
        do {
            try await model.saveModuleItem(module: module.key, item: .object(payload))
            model.showToast("已保存")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteItem() async {
        guard let id = item?.itemIdentifier else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await model.deleteModuleItem(module: module.key, id: id)
            model.showToast("已删除")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
