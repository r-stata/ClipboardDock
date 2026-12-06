import Foundation
import AppKit

enum PasteService {
    /// 把某条历史写入系统剪贴板（供后续合成 ⌘V 使用）
    static func write(_ item: ClipboardItem, store: ClipboardStore, monitor: ClipboardMonitor) {
        monitor.suppressNextDetection()
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .text:
            pb.setString(item.text ?? "", forType: .string)
        case .image:
            if let data = store.imageData(for: item) {
                pb.setData(data, forType: .png)
            }
        case .files:
            let urls: [NSURL] = (item.filePaths ?? []).map { NSURL(fileURLWithPath: $0) }
            if !urls.isEmpty { pb.writeObjects(urls) }
        }
    }
}
