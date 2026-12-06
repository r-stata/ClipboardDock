import Foundation
import AppKit

/// 轮询 NSPasteboard.changeCount，把文本 / 图片 / 文件与文件夹记录到历史。
final class ClipboardMonitor {
    private var timer: Timer?
    private var lastChangeCount: Int = 0
    private var lastFingerprint: String?
    private let store: ClipboardStore

    init(store: ClipboardStore) {
        self.store = store
    }

    func start() {
        lastChangeCount = NSPasteboard.general.changeCount
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 在 App 自己写入剪贴板前调用，避免把粘贴动作当成新复制记录。
    func suppressNextDetection() {
        store.suppressNextChange = true
        lastChangeCount = NSPasteboard.general.changeCount
    }

    private func tick() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount

        if store.suppressNextChange {
            store.suppressNextChange = false
            return
        }

        guard let (item, fp) = read(pb) else { return }
        guard fp != lastFingerprint else { return }
        lastFingerprint = fp
        store.add(item)
    }

    /// 立即读取当前剪贴板（供“存入槽位”使用）
    func currentItem() -> ClipboardItem? {
        read(NSPasteboard.general)?.item
    }

    private func read(_ pb: NSPasteboard) -> (item: ClipboardItem, fingerprint: String)? {
        let now = Date()
        let app = NSWorkspace.shared.frontmostApplication?.localizedName
        let id = UUID()

        // 1) 文件 / 文件夹：NSURL 读取 public.file-url
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [NSURL], !urls.isEmpty {
            let existing = urls.compactMap { $0.path }.filter { FileManager.default.fileExists(atPath: $0) }
            if !existing.isEmpty {
                let item = ClipboardItem(id: id, date: now, kind: .files,
                                         filePaths: existing, appName: app)
                let fp = ClipboardItem.fingerprint(kind: .files, text: nil, imageData: nil, paths: existing)
                return (item, fp)
            }
        }

        // 2) 图片：TIFF / PNG 统一转成 PNG 保存
        var pngData: Data?
        if let tiff = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            pngData = png
        } else if let png = pb.data(forType: .png) {
            pngData = png
        }
        if let png = pngData {
            let name = store.saveImage(png)
            let item = ClipboardItem(id: id, date: now, kind: .image,
                                     imageFile: name, appName: app)
            let fp = ClipboardItem.fingerprint(kind: .image, text: nil, imageData: png, paths: nil)
            return (item, fp)
        }

        // 3) 文本
        if let s = pb.string(forType: .string), !s.isEmpty {
            let item = ClipboardItem(id: id, date: now, kind: .text,
                                     text: s, appName: app)
            let fp = ClipboardItem.fingerprint(kind: .text, text: s, imageData: nil, paths: nil)
            return (item, fp)
        }

        return nil
    }
}
