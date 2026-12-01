import SwiftUI
import SimpleBlogKit

/// 评论审核：通过 / 拒绝 / 回复。
struct CommentsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var showPendingOnly = true
    @State private var replyTarget: Comment?
    @State private var isWorking = false
    @State private var errorMessage: String?

    private var visibleComments: [Comment] {
        let list = showPendingOnly ? model.comments.filter(\.isPending) : model.comments
        return list.sorted { ($0.date ?? "") > ($1.date ?? "") }
    }

    var body: some View {
        LazyVStack(spacing: 10) {
            Picker("筛选", selection: $showPendingOnly) {
                Text("待审核").tag(true)
                Text("全部").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.bottom, 4)

            if let errorMessage {
                ErrorBanner(message: errorMessage)
            }

            if visibleComments.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(Theme.accent.opacity(0.7))
                    Text(showPendingOnly ? "没有待审核的评论" : "还没有评论")
                        .font(.headline)
                    Text(showPendingOnly ? "审核通过后会出现在站点评论区。" : "")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 50)
            }

            ForEach(visibleComments) { comment in
                commentRow(comment)
            }
        }
        .task {
            if model.comments.isEmpty {
                await model.loadModule("comments")
            }
        }
        .refreshable {
            await model.loadModule("comments")
        }
        .sheet(item: $replyTarget) { comment in
            ReplySheet(comment: comment) { author, content in
                try await model.moderateComment(
                    comment,
                    status: comment.status ?? "approved",
                    replyAuthor: author,
                    replyContent: content
                )
            }
            .environmentObject(model)
        }
    }

    private func commentRow(_ comment: Comment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(comment.author ?? "匿名")
                    .font(.subheadline.weight(.semibold))
                if comment.isAdmin == true {
                    StatusPill(text: "站长", color: Theme.accent)
                }
                Spacer(minLength: 0)
                if let status = comment.status {
                    StatusPill(
                        text: status == "approved" ? "已通过" : (status == "pending" ? "待审核" : status),
                        color: status == "approved" ? .green : (status == "pending" ? .orange : .secondary)
                    )
                }
            }

            if let content = comment.content, !content.isEmpty {
                Text(content)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let reply = comment.replyContent, !reply.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Rectangle()
                        .fill(Theme.accent.opacity(0.5))
                        .frame(width: 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("站长回复")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                        Text(reply)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                if let target = comment.targetLabel as String?, !target.isEmpty {
                    Label(target, systemImage: "doc.text")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                if let date = comment.date {
                    Text(date)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                if comment.isPending {
                    actionButton("通过", color: .green, systemImage: "checkmark") {
                        await moderate(comment, status: "approved")
                    }
                    actionButton("拒绝", color: .red, systemImage: "xmark") {
                        await moderate(comment, status: "rejected")
                    }
                }
                actionButton("回复", color: Theme.accent, systemImage: "arrowshape.turn.up.left") {
                    replyTarget = comment
                }
            }
            .disabled(isWorking)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Theme.separator.opacity(0.14))
        )
    }

    private func actionButton(
        _ title: String,
        color: Color,
        systemImage: String,
        action: @escaping () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(color.opacity(0.12), in: Capsule())
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }

    private func moderate(_ comment: Comment, status: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await model.moderateComment(comment, status: status, replyAuthor: nil, replyContent: nil)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ReplySheet: View {
    @Environment(\.dismiss) private var dismiss
    let comment: Comment
    let onSubmit: (String, String) async throws -> Void

    @State private var author = "站长"
    @State private var content = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section { ErrorBanner(message: errorMessage) }
                }
                Section("回复内容") {
                    TextField("回复署名", text: $author)
                    TextEditor(text: $content)
                        .frame(minHeight: 120)
                }
            }
            .navigationTitle("回复评论")
            .navigationBarTitleDisplayModeInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await submit() }
                    } label: {
                        if isSaving { ProgressView() } else { Text("发送") }
                    }
                    .disabled(isSaving || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func submit() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await onSubmit(author, content.trimmingCharacters(in: .whitespacesAndNewlines))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
