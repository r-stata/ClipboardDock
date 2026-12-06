import Foundation
import AppKit
import Combine

/// 通过用户指定的同步目录（iCloud Drive / Dropbox / OneDrive / 任意文件夹）
/// 在多台 Mac 之间同步历史、槽位、收藏与图片。
final class SyncService {
    private weak var store: ClipboardStore?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastAppliedAt: Date?
    private var isBusy = false

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init(store: ClipboardStore) {
        self.store = store
    }

    func start() {
        guard let store else { return }
        store.$items.dropFirst().sink { [weak self] _ in self?.push() }.store(in: &cancellables)
        store.$slots.dropFirst().sink { [weak self] _ in self?.push() }.store(in: &cancellables)
        store.$favorites.dropFirst().sink { [weak self] _ in self?.push() }.store(in: &cancellables)

        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        cancellables.removeAll()
    }

    func push() {
        guard let store, let dir = store.syncDirectory, !dir.isEmpty else { return }
        let root = URL(fileURLWithPath: dir).appendingPathComponent("ClipboardDock", isDirectory: true)
        let fm = FileManager.default
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)

        let snapshot = store.snapshot()
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: root.appendingPathComponent("sync.json"), options: .atomic)
        syncImages(local: store.imagesDir, remote: root.appendingPathComponent("Images", isDirectory: true))
    }

    private func tick() {
        guard let store, let dir = store.syncDirectory, !dir.isEmpty, !isBusy else { return }
        let root = URL(fileURLWithPath: dir).appendingPathComponent("ClipboardDock", isDirectory: true)
        let file = root.appendingPathComponent("sync.json")
        guard let data = try? Data(contentsOf: file),
              let remote = try? decoder.decode(SyncSnapshot.self, from: data) else { return }
        guard remote.deviceID != store.deviceID else { return }
        if let last = lastAppliedAt, remote.updatedAt <= last { return }

        isBusy = true
        defer { isBusy = false }

        syncImages(local: store.imagesDir, remote: root.appendingPathComponent("Images", isDirectory: true))
        store.merge(snapshot: remote)
        lastAppliedAt = remote.updatedAt
    }

    private func syncImages(local: URL, remote: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: remote, withIntermediateDirectories: true)

        if let names = try? fm.contentsOfDirectory(atPath: local.path) {
            for name in names where name.hasSuffix(".png") {
                let dst = remote.appendingPathComponent(name)
                if !fm.fileExists(atPath: dst.path) {
                    try? fm.copyItem(at: local.appendingPathComponent(name), to: dst)
                }
            }
        }
        if let names = try? fm.contentsOfDirectory(atPath: remote.path) {
            for name in names where name.hasSuffix(".png") {
                let dst = local.appendingPathComponent(name)
                if !fm.fileExists(atPath: dst.path) {
                    try? fm.copyItem(at: remote.appendingPathComponent(name), to: dst)
                }
            }
        }
    }
}
