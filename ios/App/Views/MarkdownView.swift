import SwiftUI

/// 轻量 Markdown 渲染：标题、段落、引用、列表、代码块、分割线、独立图片。
/// 行内强调交给 AttributedString(markdown:)，不引入第三方依赖。
struct MarkdownView: View {
    let markdown: String
    var baseURL: URL?

    private var blocks: [MarkdownBlock] {
        MarkdownParser.parse(markdown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            inlineText(text)
                .font(headingFont(level))
                .padding(.top, level <= 2 ? 10 : 4)
        case .paragraph(let text):
            inlineText(text)
                .font(.body)
                .lineSpacing(4)
        case .quote(let text):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent.opacity(0.45))
                    .frame(width: 3)
                inlineText(text)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        case .listItem(let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                    .font(.body)
                    .foregroundStyle(Theme.accent)
                inlineText(text)
                    .font(.body)
            }
            .padding(.leading, 2)
        case .code(let language, let code):
            CodeBlockView(language: language, code: code)
        case .divider:
            Divider()
                .padding(.vertical, 4)
        case .image(let alt, let source):
            RemoteImage(url: resolvedURL(source), alt: alt)
        }
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .system(size: 28, weight: .bold)
        case 2: return .system(size: 23, weight: .bold)
        case 3: return .system(size: 19, weight: .semibold)
        default: return .system(size: 17, weight: .semibold)
        }
    }

    private func inlineText(_ raw: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(raw)
    }

    private func resolvedURL(_ raw: String) -> URL? {
        if let url = URL(string: raw), url.scheme != nil {
            return url
        }
        guard let baseURL else { return URL(string: raw) }
        return URL(string: raw, relativeTo: baseURL)?.absoluteURL
    }
}

struct CodeBlockView: View {
    let language: String
    let code: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Text(code)
                .font(.system(.callout, design: .monospaced))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.codeBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if !language.isEmpty {
                Text(language)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(6)
            }
        }
    }
}

struct RemoteImage: View {
    let url: URL?
    let alt: String

    var body: some View {
        if let url {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                case .failure:
                    failureView
                case .empty:
                    placeholder
                @unknown default:
                    placeholder
                }
            }
        } else {
            failureView
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Theme.cardBackground)
            .frame(height: 160)
            .overlay(ProgressView())
    }

    private var failureView: some View {
        HStack(spacing: 8) {
            Image(systemName: "photo")
            Text(alt.isEmpty ? "图片加载失败" : alt)
                .lineLimit(2)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

enum MarkdownBlock: Equatable {
    case heading(Int, String)
    case paragraph(String)
    case quote(String)
    case listItem(String)
    case code(String, String)
    case divider
    case image(String, String)
}

enum MarkdownParser {
    static func parse(_ text: String) -> [MarkdownBlock] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var codeLines: [String] = []
        var codeLanguage = ""
        var inCode = false

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: "\n")))
            paragraph.removeAll()
        }

        func flushCode() {
            guard inCode else { return }
            blocks.append(.code(codeLanguage, codeLines.joined(separator: "\n")))
            codeLines.removeAll()
            codeLanguage = ""
            inCode = false
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCode {
                    flushCode()
                } else {
                    flushParagraph()
                    inCode = true
                    codeLanguage = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
                continue
            }

            if inCode {
                codeLines.append(line)
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                continue
            }

            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.divider)
                continue
            }

            if let heading = headingBlock(trimmed) {
                flushParagraph()
                blocks.append(heading)
                continue
            }

            if trimmed.hasPrefix(">") {
                flushParagraph()
                blocks.append(.quote(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)))
                continue
            }

            if let image = imageBlock(trimmed) {
                flushParagraph()
                blocks.append(image)
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
                flushParagraph()
                blocks.append(.listItem(String(trimmed.dropFirst(2))))
                continue
            }

            if let item = orderedItem(trimmed) {
                flushParagraph()
                blocks.append(.listItem(item))
                continue
            }

            paragraph.append(trimmed)
        }

        flushCode()
        flushParagraph()
        return blocks
    }

    private static func headingBlock(_ line: String) -> MarkdownBlock? {
        var level = 0
        for character in line {
            if character == "#" {
                level += 1
            } else {
                break
            }
        }
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.hasPrefix(" ") else { return nil }
        return .heading(level, String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    private static func imageBlock(_ line: String) -> MarkdownBlock? {
        guard line.hasPrefix("!["), let close = line.range(of: "]("), line.hasSuffix(")") else {
            return nil
        }
        let alt = String(line[line.index(line.startIndex, offsetBy: 2)..<close.lowerBound])
        let url = String(line[close.upperBound..<line.index(before: line.endIndex)])
        guard !url.isEmpty else { return nil }
        return .image(alt, url)
    }

    private static func orderedItem(_ line: String) -> String? {
        guard let dot = line.firstIndex(of: ".") else { return nil }
        let prefix = line[line.startIndex..<dot]
        guard !prefix.isEmpty, prefix.allSatisfy({ $0.isNumber }) else { return nil }
        let rest = line[line.index(after: dot)...]
        guard rest.hasPrefix(" ") else { return nil }
        return String(rest.dropFirst())
    }
}
