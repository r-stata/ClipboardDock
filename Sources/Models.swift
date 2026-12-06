import Foundation
import AppKit

enum ItemKind: String, Codable {
    case text
    case image
    case files
}

struct ClipboardItem: Codable, Identifiable, Hashable {
    let id: UUID
    let date: Date
    let kind: ItemKind
    var text: String?
    /// 图片保存在 支持目录/ClipboardDock/Images/ 下的文件名（PNG）
    var imageFile: String?
    /// 文件或文件夹的绝对路径
    var filePaths: [String]?
    /// 复制来源应用
    var appName: String?
    /// 图片 OCR 结果缓存
    var ocrText: String?

    var title: String {
        switch kind {
        case .text:
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { return "空白文本" }
            let oneLine = t.components(separatedBy: .newlines).first ?? t
            return String(oneLine.prefix(160))
        case .image:
            return "图片"
        case .files:
            guard let paths = filePaths, !paths.isEmpty else { return "文件" }
            if paths.count == 1 {
                return (paths[0] as NSString).lastPathComponent
            }
            return "\(paths.count) 个项目"
        }
    }

    var subtitle: String {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        var s = f.string(from: date)
        if let app = appName, !app.isEmpty { s += "  ·  \(app)" }
        return s
    }

    var contentDescription: String {
        switch kind {
        case .text: return "文本 · \((text ?? "").count) 字符"
        case .image:
            if let ocr = ocrText, !ocr.isEmpty { return "图片 · OCR \(ocr.count) 字" }
            return "图片"
        case .files: return "\(filePaths?.count ?? 0) 个文件/文件夹"
        }
    }
}

extension ClipboardItem {
    /// 用于去重与比较的指纹；图片用数据前若干字节近似
    static func fingerprint(kind: ItemKind, text: String?, imageData: Data?, paths: [String]?) -> String {
        switch kind {
        case .text:
            return "t:" + (text ?? "")
        case .image:
            guard let d = imageData else { return "i:empty" }
            let head = d.prefix(48).base64EncodedString()
            return "i:\(d.count):\(head)"
        case .files:
            return "f:" + (paths ?? []).joined(separator: "|")
        }
    }
}

// MARK: - 收藏

struct Favorite: Codable, Identifiable, Hashable {
    let id: UUID
    let itemID: UUID
    var tag: String
    let createdAt: Date
    var note: String?

    init(id: UUID = UUID(), itemID: UUID, tag: String, createdAt: Date = Date(), note: String? = nil) {
        self.id = id
        self.itemID = itemID
        self.tag = tag
        self.createdAt = createdAt
        self.note = note
    }
}

// MARK: - 解析后的表格

struct ParsedTable: Codable, Identifiable, Hashable {
    let id: UUID
    let rows: [[String]]
    let source: String

    init(rows: [[String]], source: String) {
        self.id = UUID()
        self.rows = rows
        self.source = source
    }
}

// MARK: - 同步快照

struct SyncSnapshot: Codable {
    let deviceID: String
    let updatedAt: Date
    let items: [ClipboardItem]
    let slots: [Int: UUID]
    let favorites: [Favorite]
}
