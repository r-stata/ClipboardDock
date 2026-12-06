import Foundation
import AppKit

// MARK: - 纯文本粘贴

enum PlainTextService {
    /// 从系统剪贴板取纯文本（丢弃 HTML / RTF 样式）
    static func currentText() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    /// 只写入 .string，供后续合成 ⌘V 使用
    static func write(_ text: String, monitor: ClipboardMonitor) {
        monitor.suppressNextDetection()
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}

// MARK: - 路径转代码

enum PathFormat: String, CaseIterable, Identifiable {
    case r
    case python
    case posix
    case relative

    var id: String { rawValue }

    var label: String {
        switch self {
        case .r: return "R 字符串"
        case .python: return "Python Path"
        case .posix: return "POSIX 路径"
        case .relative: return "相对路径"
        }
    }
}

enum PathConverter {
    static func convert(paths: [String], format: PathFormat, projectRoot: String?) -> String {
        switch format {
        case .r:
            let exprs = paths.map { "r\"\($0)\"" }
            return exprs.count == 1 ? exprs[0] : "c(\n  \(exprs.joined(separator: ",\n  "))\n)"
        case .python:
            let exprs = paths.map { "Path(\"\($0)\")" }
            return exprs.count == 1 ? exprs[0] : "[\n  \(exprs.joined(separator: ",\n  "))\n]"
        case .posix:
            return paths.joined(separator: "\n")
        case .relative:
            let root = projectRoot ?? NSHomeDirectory()
            return paths.map { relative($0, from: root) }.joined(separator: "\n")
        }
    }

    static func relative(_ path: String, from root: String) -> String {
        let p = (path as NSString).standardizingPath
        let r = (root as NSString).standardizingPath
        let home = NSHomeDirectory()

        if r == p { return "." }
        if p.hasPrefix(r + "/") { return String(p.dropFirst(r.count + 1)) }
        if p.hasPrefix(home + "/") { return "~/" + String(p.dropFirst(home.count + 1)) }
        return p
    }
}

// MARK: - 历史导出

enum ExportFormat: String, CaseIterable, Identifiable {
    case csv
    case markdown

    var id: String { rawValue }
    var label: String { self == .csv ? "CSV" : "Markdown" }
    var fileExtension: String { self == .csv ? "csv" : "md" }
}

enum ExportService {
    static func csv(items: [ClipboardItem], favorites: [Favorite], slots: [Int: UUID]) -> String {
        var lines = ["日期,类型,内容,来源应用,标签,槽位"]
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        for item in items {
            let tag = favorites.first { $0.itemID == item.id }?.tag ?? ""
            let slot = slots.first { $0.value == item.id }?.key
            let content: String
            switch item.kind {
            case .text: content = item.text ?? ""
            case .image: content = item.ocrText ?? "[图片]"
            case .files: content = (item.filePaths ?? []).joined(separator: "\n")
            }
            let row = [
                df.string(from: item.date),
                item.kind.rawValue,
                content,
                item.appName ?? "",
                tag,
                slot.map(String.init) ?? ""
            ]
            lines.append(row.map(csvCell).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static func markdown(items: [ClipboardItem], favorites: [Favorite], slots: [Int: UUID]) -> String {
        var lines = ["# ClipboardDock 历史导出", "", "共 \(items.count) 条", ""]
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        for item in items {
            let tag = favorites.first { $0.itemID == item.id }?.tag
            let slot = slots.first { $0.value == item.id }?.key
            var meta = [df.string(from: item.date), item.kind.rawValue]
            if let tag { meta.append("收藏:\(tag)") }
            if let slot { meta.append("槽位:\(slot)") }
            if let app = item.appName { meta.append(app) }
            lines.append("## \(meta.joined(separator: " · "))")
            lines.append("")
            switch item.kind {
            case .text:
                lines.append("```text")
                lines.append(item.text ?? "")
                lines.append("```")
            case .image:
                lines.append(item.ocrText.map { "图片 OCR：\n\n\($0)" } ?? "图片（未识别）")
            case .files:
                for p in item.filePaths ?? [] { lines.append("- `\(p)`") }
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    private static func csvCell(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}
