import SwiftUI
import SimpleBlogKit

/// 探针：展示服务器状态，支持手动触发一次探测。
struct ProbeView: View {
    @EnvironmentObject private var model: AppModel

    @State private var isRunning = false
    @State private var errorText: String?

    private var info: ProbeServers? { model.probeInfo }
    private var servers: [JSONValue] { info?.servers ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            overviewCard

            if info?.enabled == false {
                ContentUnavailableView(
                    "探针未启用",
                    systemImage: "dot.radiowaves.left.and.right",
                    description: Text("在站点设置里打开「探针」后，这里会显示服务器状态。")
                )
                .frame(maxWidth: .infinity, minHeight: 220)
            } else if servers.isEmpty {
                ContentUnavailableView(
                    model.isLoadingProbe ? "正在加载…" : "暂无服务器",
                    systemImage: "server.rack",
                    description: Text(model.isLoadingProbe ? "" : "刷新或点「立即探测」试试。")
                )
                .frame(maxWidth: .infinity, minHeight: 220)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(servers.enumerated()), id: \.offset) { _, server in
                        ServerRow(server: server)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.bottom, 24)
        .task {
            if model.probeInfo == nil {
                await model.loadProbe()
            }
        }
        .refreshable {
            await model.loadProbe()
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

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(info?.label ?? "服务器探针")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(info?.provider ?? "未配置数据源")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer(minLength: 0)
                Button {
                    Task { await run() }
                } label: {
                    if isRunning {
                        ProgressView()
                    } else {
                        Label("立即探测", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(isRunning || info?.enabled == false)
            }

            if let stats = info?.stats?.objectValue, !stats.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(stats.keys.sorted(), id: \.self) { key in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(stats[key]?.displayText ?? "—")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text(key)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.surfaceMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }

            if let panel = info?.panelUrl, let url = URL(string: panel) {
                Link(destination: url) {
                    Label("打开探针面板", systemImage: "arrow.up.right.square")
                        .font(.system(size: 12, weight: .medium))
                }
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
        .padding(.horizontal, 20)
    }

    private func run() async {
        isRunning = true
        defer { isRunning = false }
        do {
            try await model.runProbe()
            model.showToast("已触发探测")
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct ServerRow: View {
    let server: JSONValue

    private var object: [String: JSONValue] { server.objectValue ?? [:] }

    private var name: String {
        object["name"]?.stringValue
            ?? object["title"]?.stringValue
            ?? object["host"]?.stringValue
            ?? "服务器"
    }

    private var subtitle: String {
        object["url"]?.stringValue
            ?? object["host"]?.stringValue
            ?? object["location"]?.stringValue
            ?? ""
    }

    private var isOnline: Bool {
        if let online = object["online"]?.boolValue { return online }
        if let status = object["status"]?.stringValue {
            return ["up", "online", "ok"].contains(status.lowercased())
        }
        return true
    }

    private var extra: [(String, String)] {
        let skip: Set<String> = ["name", "title", "url", "host", "status", "online", "location"]
        return object
            .filter { !skip.contains($0.key) }
            .sorted { $0.key < $1.key }
            .prefix(4)
            .map { ($0.key, $0.value.displayText) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .fill(isOnline ? Theme.success : Theme.danger)
                    .frame(width: 8, height: 8)
                Text(name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                StatusPill(text: isOnline ? "在线" : "离线", tone: isOnline ? .success : .danger)
            }
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
            if !extra.isEmpty {
                HStack(spacing: 10) {
                    ForEach(extra, id: \.0) { pair in
                        Text("\(pair.0) \(pair.1)")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.border, lineWidth: 1)
        )
    }
}
