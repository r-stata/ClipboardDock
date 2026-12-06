import AppKit
import SwiftUI
import Combine
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu?
    private var popover: NSPopover!
    private var onboardingWindow: NSWindow?
    private var toastWindow: NSWindow?
    private var previewWindow: NSWindow?
    private var tableWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var searchController: SearchWindowController!
    private var previousApp: NSRunningApplication?

    private let store = ClipboardStore()
    private lazy var monitor = ClipboardMonitor(store: store)
    private let hotkeys = HotkeyManager()
    private lazy var syncService = SyncService(store: store)
    private var actions: HistoryActions!

    // MARK: - 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupActions()
        setupPopover()
        buildMenu()
        installStatusMenuMonitor()

        searchController = SearchWindowController(store: store, onPaste: { [weak self] item in
            self?.writeAndPaste(item)
        })

        monitor.start()
        syncService.start()
        wireHotkeys()

        let tapOK = hotkeys.start()
        if !tapOK || !HotkeyManager.accessibilityTrusted() {
            showOnboarding()
        }

        if CommandLine.arguments.contains("--preview") {
            showPreviewWindow()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        hotkeys.stop()
        syncService.stop()
        store.pruneOrphanImages()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: - 动作接线

    private func setupActions() {
        actions = HistoryActions(
            paste: { [weak self] item in self?.paste(item) },
            pastePlain: { [weak self] item in self?.pastePlain(item) },
            assign: { [weak self] n, item in self?.assign(n, item: item) },
            favorite: { [weak self] item, tag in
                self?.store.addFavorite(itemID: item.id, tag: tag)
                self?.showToast("已收藏到「\(tag)」")
            },
            unfavorite: { [weak self] item in
                self?.store.removeFavorite(itemID: item.id)
                self?.showToast("已取消收藏")
            },
            ocr: { [weak self] item in self?.ocr(item) },
            table: { [weak self] item in self?.showTablePreview(item) },
            path: { [weak self] item, format in self?.convertPath(item, format: format) }
        )
    }

    private func wireHotkeys() {
        hotkeys.onAssignSlot = { [weak self] n in
            guard let self, let item = self.monitor.currentItem() else { return }
            self.assign(n, item: item)
        }
        hotkeys.onPasteSlot = { [weak self] n in
            guard let self, let item = self.store.item(in: n) else { return }
            self.paste(item)
        }
        hotkeys.onPlainTextPaste = { [weak self] in
            self?.plainPasteCurrent()
        }
        hotkeys.onOpenSearch = { [weak self] in
            self?.searchController.show()
        }
    }

    // MARK: - 菜单栏

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = makeMenuIcon()
            button.image?.isTemplate = false
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.toolTip = "ClipboardDock · 点击打开剪切板历史"
        }
    }

    private func makeMenuIcon() -> NSImage {
        let size = NSSize(width: 22, height: 22)
        let image = NSImage(size: size)
        image.lockFocus()
        guard let ctx = NSGraphicsContext.current?.cgContext else {
            image.unlockFocus()
            return image
        }
        let r = NSRect(origin: .zero, size: size)
        let path = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
        ctx.saveGState()
        ctx.addPath(roundedCGPath(r.insetBy(dx: 1, dy: 1), radius: 5))
        ctx.clip()
        let colors = [
            CGColor(red: 0.36, green: 0.55, blue: 0.95, alpha: 0.95),
            CGColor(red: 0.22, green: 0.76, blue: 0.80, alpha: 0.95)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: 22), options: [])
        }
        ctx.restoreGState()
        path.lineWidth = 0

        let board = NSBezierPath(roundedRect: NSRect(x: 6.5, y: 5.5, width: 9, height: 11), xRadius: 1.6, yRadius: 1.6)
        NSColor.white.setStroke()
        board.lineWidth = 1.5
        board.stroke()
        let clip = NSBezierPath(roundedRect: NSRect(x: 9, y: 14.5, width: 4, height: 2.5), xRadius: 0.8, yRadius: 0.8)
        NSColor.white.setFill()
        clip.fill()
        NSColor.white.withAlphaComponent(0.8).setStroke()
        let l1 = NSBezierPath(); l1.move(to: NSPoint(x: 8.5, y: 11.5)); l1.line(to: NSPoint(x: 13.5, y: 11.5)); l1.lineWidth = 1; l1.stroke()
        let l2 = NSBezierPath(); l2.move(to: NSPoint(x: 8.5, y: 8.8)); l2.line(to: NSPoint(x: 12, y: 8.8)); l2.lineWidth = 1; l2.stroke()

        image.unlockFocus()
        return image
    }

    private func roundedCGPath(_ rect: NSRect, radius: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(origin: rect.origin, size: rect.size),
               cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func buildMenu() {
        let menu = NSMenu()

        let show = NSMenuItem(title: "打开剪切板历史", action: #selector(showPopover(_:)), keyEquivalent: "")
        show.target = self
        menu.addItem(show)

        let search = NSMenuItem(title: "悬浮搜索…", action: #selector(openSearch(_:)), keyEquivalent: "k")
        search.keyEquivalentModifierMask = [.command, .shift]
        search.target = self
        menu.addItem(search)

        let plain = NSMenuItem(title: "纯文本粘贴", action: #selector(plainPasteFromMenu(_:)), keyEquivalent: "v")
        plain.keyEquivalentModifierMask = [.command, .shift]
        plain.target = self
        menu.addItem(plain)
        menu.addItem(NSMenuItem.separator())

        let assign = NSMenuItem(title: "保存当前内容到槽位", action: nil, keyEquivalent: "")
        let assignSub = NSMenu()
        for n in 1...9 {
            let i = NSMenuItem(title: "槽位 \(n)", action: #selector(assignCurrentFromMenu(_:)), keyEquivalent: "")
            i.tag = n; i.target = self; assignSub.addItem(i)
        }
        assign.submenu = assignSub
        menu.addItem(assign)

        let paste = NSMenuItem(title: "从槽位粘贴", action: nil, keyEquivalent: "")
        let pasteSub = NSMenu()
        for n in 1...9 {
            let i = NSMenuItem(title: "槽位 \(n)", action: #selector(pasteSlotFromMenu(_:)), keyEquivalent: "")
            i.tag = n; i.target = self; pasteSub.addItem(i)
        }
        paste.submenu = pasteSub
        menu.addItem(paste)

        let export = NSMenuItem(title: "导出历史", action: nil, keyEquivalent: "")
        let exportSub = NSMenu()
        for f in ExportFormat.allCases {
            let i = NSMenuItem(title: f.label, action: #selector(exportFromMenu(_:)), keyEquivalent: "")
            i.tag = f == .csv ? 0 : 1; i.target = self; exportSub.addItem(i)
        }
        export.submenu = exportSub
        menu.addItem(export)

        menu.addItem(NSMenuItem.separator())
        let settings = NSMenuItem(title: "同步与路径设置…", action: #selector(openSettings(_:)), keyEquivalent: "")
        settings.target = self
        menu.addItem(settings)
        let perm = NSMenuItem(title: "权限设置…", action: #selector(openPermissions(_:)), keyEquivalent: "")
        perm.target = self
        menu.addItem(perm)
        let quit = NSMenuItem(title: "退出 ClipboardDock", action: #selector(quitApp(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        // 不把 menu 赋给 statusItem：一旦赋值，左键点击将只显示菜单而不再触发
        // 按钮的 togglePopover 动作。改为右键点击时手动弹出该菜单。
        statusMenu = menu
    }

    private func installStatusMenuMonitor() {
        NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] event in
            guard let self,
                  let button = self.statusItem.button,
                  event.window === button.window else { return event }
            self.statusMenu?.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
            return nil
        }
    }

    // MARK: - 弹窗

    private func setupPopover() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 430, height: 580)
        popover.behavior = .transient
        popover.animates = true

        let root = NSHostingController(rootView: ContentView(
            store: store,
            actions: actions,
            onExport: { [weak self] format in self?.export(format) },
            onSettings: { [weak self] in self?.showSettings() }
        ))
        popover.contentViewController = root
        root.view.appearance = NSAppearance(named: .vibrantLight)
        root.view.wantsLayer = true
        root.view.layer?.backgroundColor = NSColor.clear.cgColor
    }

    @objc private func togglePopover(_ sender: Any?) {
        if popover.isShown { popover.performClose(sender) } else { showPopover(sender) }
    }

    @objc private func showPopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        previousApp = NSWorkspace.shared.frontmostApplication
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showPreviewWindow() {
        let root = NSHostingController(rootView: ContentView(
            store: store,
            actions: actions,
            onExport: { [weak self] format in self?.export(format) },
            onSettings: { [weak self] in self?.showSettings() }
        ))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 430, height: 580),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "ClipboardDock 预览"
        window.titlebarAppearsTransparent = true
        window.contentViewController = root
        root.view.appearance = NSAppearance(named: .vibrantLight)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        previewWindow = window
    }

    // MARK: - 粘贴与转换

    private func assign(_ n: Int, item: ClipboardItem) {
        store.assign(slot: n, item: item)
        showToast("已存入槽位 \(n)")
    }

    private func paste(_ item: ClipboardItem) {
        if popover.isShown {
            popover.performClose(nil)
            previousApp?.activate(options: [.activateIgnoringOtherApps])
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { self.writeAndPaste(item) }
        } else {
            writeAndPaste(item)
        }
    }

    private func writeAndPaste(_ item: ClipboardItem) {
        PasteService.write(item, store: store, monitor: monitor)
        hotkeys.synthesizePaste()
    }

    private func plainText(for item: ClipboardItem) -> String {
        switch item.kind {
        case .text: return item.text ?? ""
        case .image: return item.ocrText ?? item.title
        case .files: return (item.filePaths ?? []).joined(separator: "\n")
        }
    }

    private func pastePlain(_ item: ClipboardItem) {
        let text = plainText(for: item)
        guard !text.isEmpty else { return }
        if popover.isShown {
            popover.performClose(nil)
            previousApp?.activate(options: [.activateIgnoringOtherApps])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            PlainTextService.write(text, monitor: self.monitor)
            self.hotkeys.synthesizePaste()
        }
    }

    private func plainPasteCurrent() {
        guard let text = PlainTextService.currentText(), !text.isEmpty else { return }
        PlainTextService.write(text, monitor: monitor)
        hotkeys.synthesizePaste()
    }

    private func convertPath(_ item: ClipboardItem, format: PathFormat) {
        guard let paths = item.filePaths, !paths.isEmpty else { return }
        let text = PathConverter.convert(paths: paths, format: format, projectRoot: store.projectRoot)
        copyToPasteboard(text)
        showToast("路径代码已复制")
    }

    private func copyToPasteboard(_ text: String) {
        monitor.suppressNextDetection()
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    // MARK: - OCR

    private func ocr(_ item: ClipboardItem) {
        guard let data = store.imageData(for: item), let image = NSImage(data: data) else {
            showToast("无法读取图片")
            return
        }
        showToast("正在识别文字…")
        OCRService.recognize(image: image) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let text):
                    guard !text.isEmpty else { self.showToast("未识别到文字"); return }
                    var updated = item
                    updated.ocrText = text
                    self.store.updateItem(updated)
                    let newItem = ClipboardItem(id: UUID(), date: Date(), kind: .text,
                                                text: text, appName: "OCR")
                    self.store.add(newItem)
                    self.showToast("已识别 \(text.count) 字")
                case .failure(let error):
                    self.showToast("识别失败：\(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - 表格预览

    private func showTablePreview(_ item: ClipboardItem) {
        guard let text = item.text, let table = TableParser.parse(text) else {
            showToast("未识别到表格结构")
            return
        }
        let root = NSHostingController(rootView: TablePreviewView(
            table: table,
            onCopy: { [weak self] s in
                self?.copyToPasteboard(s)
                self?.showToast("已复制")
            },
            onSaveCSV: { [weak self] csv in
                self?.saveTextFile(csv, ext: "csv", name: "clipboard-table")
            }
        ))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 440),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "表格解析"
        window.titlebarAppearsTransparent = true
        window.contentViewController = root
        root.view.appearance = NSAppearance(named: .vibrantLight)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        tableWindow = window
    }

    // MARK: - 导出与设置

    private func export(_ format: ExportFormat) {
        let text = format == .csv
            ? ExportService.csv(items: store.items, favorites: store.favorites, slots: store.slots)
            : ExportService.markdown(items: store.items, favorites: store.favorites, slots: store.slots)
        saveTextFile(text, ext: format.fileExtension, name: "clipboarddock-history")
    }

    private func saveTextFile(_ text: String, ext: String, name: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(name).\(ext)"
        if let type = UTType(filenameExtension: ext) { panel.allowedContentTypes = [type] }
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func showSettings() {
        if settingsWindow == nil {
            let root = NSHostingController(rootView: SettingsView(
                store: store,
                onDone: { [weak self] in self?.settingsWindow?.orderOut(nil) },
                onSyncChanged: { [weak self] in self?.syncService.push() }
            ))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 470, height: 300),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "设置"
            window.titlebarAppearsTransparent = true
            window.contentViewController = root
            root.view.appearance = NSAppearance(named: .vibrantLight)
            settingsWindow = window
        }
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - 菜单动作

    @objc private func assignCurrentFromMenu(_ sender: NSMenuItem) {
        guard let item = monitor.currentItem() else { return }
        assign(sender.tag, item: item)
    }

    @objc private func pasteSlotFromMenu(_ sender: NSMenuItem) {
        guard let item = store.item(in: sender.tag) else { return }
        paste(item)
    }

    @objc private func openSearch(_ sender: Any?) { searchController.show() }
    @objc private func plainPasteFromMenu(_ sender: Any?) { plainPasteCurrent() }
    @objc private func exportFromMenu(_ sender: NSMenuItem) {
        export(sender.tag == 0 ? .csv : .markdown)
    }
    @objc private func openSettings(_ sender: Any?) { showSettings() }

    @objc private func openPermissions(_ sender: Any?) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc private func quitApp(_ sender: Any?) { NSApp.terminate(nil) }

    // MARK: - 引导与提示

    private func showOnboarding() {
        let root = NSHostingController(rootView: OnboardingView(
            onDone: { [weak self] in self?.onboardingWindow?.orderOut(nil) }
        ))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 400),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "ClipboardDock"
        window.titlebarAppearsTransparent = true
        window.contentViewController = root
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow = window
    }

    private func showToast(_ text: String) {
        DispatchQueue.main.async {
            let view = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 220, height: 40))
            view.material = .hudWindow
            view.blendingMode = .behindWindow
            view.state = .active
            view.wantsLayer = true
            view.layer?.cornerRadius = 10

            let label = NSTextField(labelWithString: text)
            label.frame = NSRect(x: 8, y: 10, width: 204, height: 20)
            label.alignment = .center
            label.font = .systemFont(ofSize: 12, weight: .medium)
            label.textColor = .labelColor
            view.addSubview(label)

            let window = NSWindow(contentRect: view.frame, styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.contentView = view
            window.isOpaque = false
            window.backgroundColor = .clear
            window.level = .floating
            if let button = self.statusItem.button, let barWindow = button.window {
                window.setFrameOrigin(NSPoint(x: barWindow.frame.minX - 90,
                                              y: barWindow.frame.minY - 56))
            }
            window.alphaValue = 0
            window.orderFront(nil)
            self.toastWindow = window

            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.18
                window.animator().alphaValue = 1
            } completionHandler: {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    NSAnimationContext.runAnimationGroup { c in
                        c.duration = 0.28
                        window.animator().alphaValue = 0
                    } completionHandler: {
                        window.orderOut(nil)
                    }
                }
            }
        }
    }
}
