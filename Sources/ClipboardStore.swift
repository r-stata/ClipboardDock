import Foundation
import AppKit
import Combine

/// 负责历史记录、1~9 编号槽位、收藏夹与设置的持久化。
final class ClipboardStore: ObservableObject {
    @Published var items: [ClipboardItem] = []
    @Published var slots: [Int: UUID] = [:]
    @Published var favorites: [Favorite] = []
    @Published var current: ClipboardItem?
    @Published var syncDirectory: String?
    @Published var projectRoot: String?

    /// 当 App 自己写入剪贴板（从槽位粘贴）时，跳过本次变更记录，避免自我污染历史。
    var suppressNextChange = false

    /// 跨设备同步用的稳定设备标识
    let deviceID: String

    private let fm = FileManager.default
    let base: URL
    let imagesDir: URL
    private let historyFile: URL
    private let slotsFile: URL
    private let favoritesFile: URL
    private let settingsFile: URL

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// 后台串行队列：所有落盘都在这里完成，避免阻塞主线程 runloop。
    /// CGEventTap 的回调挂在主线程，主线程被写盘长时间占用时，系统会临时禁用
    /// 事件监听（tapDisabledByTimeout），表现为「第一次 ⌘C / ⌘V 没反应，第二次才行」。
    private let ioQueue = DispatchQueue(label: "com.clipboarddock.io", qos: .utility)

    init() {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        base = appSupport.appendingPathComponent("ClipboardDock", isDirectory: true)
        imagesDir = base.appendingPathComponent("Images", isDirectory: true)
        historyFile = base.appendingPathComponent("history.json")
        slotsFile = base.appendingPathComponent("slots.json")
        favoritesFile = base.appendingPathComponent("favorites.json")
        settingsFile = base.appendingPathComponent("settings.json")
        try? fm.createDirectory(at: imagesDir, withIntermediateDirectories: true)

        let defaults = UserDefaults.standard
        if let saved = defaults.string(forKey: "ClipboardDock.deviceID") {
            deviceID = saved
        } else {
            let new = UUID().uuidString
            defaults.set(new, forKey: "ClipboardDock.deviceID")
            deviceID = new
        }

        load()
    }

    // MARK: - 持久化

    private struct Settings: Codable {
        var syncDirectory: String?
        var projectRoot: String?
    }

    private func load() {
        if let data = try? Data(contentsOf: historyFile),
           let decoded = try? decoder.decode([ClipboardItem].self, from: data) {
            items = decoded
        }
        if let data = try? Data(contentsOf: slotsFile),
           let decoded = try? decoder.decode([Int: UUID].self, from: data) {
            slots = decoded
        }
        if let data = try? Data(contentsOf: favoritesFile),
           let decoded = try? decoder.decode([Favorite].self, from: data) {
            favorites = decoded
        }
        if let data = try? Data(contentsOf: settingsFile),
           let decoded = try? decoder.decode(Settings.self, from: data) {
            syncDirectory = decoded.syncDirectory
            projectRoot = decoded.projectRoot
        }
        current = items.first
    }

    /// 在当前线程先取快照，再把编码与写盘整体丢到后台串行队列。
    /// 快照是值类型，避免后台线程直接读取 @Published 属性造成数据竞争。
    /// 串行队列保证多次调用按入队顺序落盘，不会互相覆盖。
    private func persist<T: Encodable>(_ snapshot: T, to url: URL) {
        ioQueue.async { [weak self] in
            guard let self = self, let data = try? self.encoder.encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    private func saveHistory() {
        persist(items, to: historyFile)
    }

    private func saveSlots() {
        persist(slots, to: slotsFile)
    }

    private func saveFavorites() {
        persist(favorites, to: favoritesFile)
    }

    func saveSettings() {
        let s = Settings(syncDirectory: syncDirectory, projectRoot: projectRoot)
        persist(s, to: settingsFile)
    }

    /// 供同步服务在变更数据后统一落盘
    func saveAll() {
        saveHistory()
        saveSlots()
        saveFavorites()
        saveSettings()
    }

    // MARK: - 增删改

    func saveImage(_ data: Data) -> String {
        let name = UUID().uuidString + ".png"
        try? data.write(to: imagesDir.appendingPathComponent(name), options: .atomic)
        return name
    }

    func imageData(for item: ClipboardItem) -> Data? {
        guard let name = item.imageFile else { return nil }
        return try? Data(contentsOf: imagesDir.appendingPathComponent(name))
    }

    func add(_ item: ClipboardItem) {
        DispatchQueue.main.async {
            self.items.insert(item, at: 0)
            self.current = item
            self.saveHistory()
        }
    }

    func updateItem(_ item: ClipboardItem) {
        DispatchQueue.main.async {
            guard let idx = self.items.firstIndex(where: { $0.id == item.id }) else { return }
            self.items[idx] = item
            self.saveHistory()
        }
    }

    func assign(slot: Int, item: ClipboardItem) {
        DispatchQueue.main.async {
            self.slots[slot] = item.id
            if !self.items.contains(where: { $0.id == item.id }) {
                self.items.insert(item, at: 0)
                self.saveHistory()
            }
            self.saveSlots()
        }
    }

    func item(in slot: Int) -> ClipboardItem? {
        guard let id = slots[slot] else { return nil }
        return items.first { $0.id == id }
    }

    func item(withID id: UUID) -> ClipboardItem? {
        items.first { $0.id == id }
    }

    func slotNumber(for itemID: UUID) -> Int? {
        slots.first { $0.value == itemID }?.key
    }

    func remove(id: UUID) {
        DispatchQueue.main.async {
            self.items.removeAll { $0.id == id }
            self.slots = self.slots.filter { $0.value != id }
            self.favorites.removeAll { $0.itemID == id }
            if self.current?.id == id { self.current = self.items.first }
            self.saveHistory()
            self.saveSlots()
            self.saveFavorites()
        }
    }

    func clearHistory(keepSlots: Bool = true) {
        DispatchQueue.main.async {
            if keepSlots {
                let keepIDs = Set(self.slots.values).union(self.favorites.map { $0.itemID })
                self.items = self.items.filter { keepIDs.contains($0.id) }
            } else {
                self.items = []
                self.slots = [:]
                self.saveSlots()
            }
            self.current = self.items.first
            self.saveHistory()
        }
    }

    // MARK: - 收藏夹

    var allTags: [String] {
        Array(Set(favorites.map { $0.tag })).sorted()
    }

    func isFavorite(_ id: UUID) -> Bool {
        favorites.contains { $0.itemID == id }
    }

    func favorite(for id: UUID) -> Favorite? {
        favorites.first { $0.itemID == id }
    }

    func addFavorite(itemID: UUID, tag: String, note: String? = nil) {
        DispatchQueue.main.async {
            if let idx = self.favorites.firstIndex(where: { $0.itemID == itemID }) {
                self.favorites[idx].tag = tag
                if let note { self.favorites[idx].note = note }
            } else {
                self.favorites.append(Favorite(itemID: itemID, tag: tag, note: note))
            }
            self.saveFavorites()
        }
    }

    func removeFavorite(itemID: UUID) {
        DispatchQueue.main.async {
            self.favorites.removeAll { $0.itemID == itemID }
            self.saveFavorites()
        }
    }

    func renameTag(from old: String, to new: String) {
        DispatchQueue.main.async {
            for i in self.favorites.indices where self.favorites[i].tag == old {
                self.favorites[i].tag = new
            }
            self.saveFavorites()
        }
    }

    // MARK: - 同步

    func snapshot() -> SyncSnapshot {
        SyncSnapshot(deviceID: deviceID, updatedAt: Date(),
                     items: items, slots: slots, favorites: favorites)
    }

    /// 合并远端快照：按 ID 取并集（同 ID 取较新 date），槽位与收藏按远端覆盖。
    func merge(snapshot: SyncSnapshot) {
        DispatchQueue.main.async {
            var byID: [UUID: ClipboardItem] = [:]
            for item in self.items { byID[item.id] = item }
            for item in snapshot.items {
                if let local = byID[item.id] {
                    if item.date > local.date { byID[item.id] = item }
                } else {
                    byID[item.id] = item
                }
            }
            self.items = byID.values.sorted { $0.date > $1.date }
            self.slots = snapshot.slots
            self.favorites = snapshot.favorites
            self.current = self.items.first
            self.saveAll()
        }
    }

    func pruneOrphanImages() {
        let used = Set(items.compactMap { $0.imageFile })
        guard let names = try? fm.contentsOfDirectory(atPath: imagesDir.path) else { return }
        for name in names where !used.contains(name) {
            try? fm.removeItem(at: imagesDir.appendingPathComponent(name))
        }
    }
}
