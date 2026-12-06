import SwiftUI
import AppKit
import Combine

final class SearchModel: ObservableObject {
    @Published var query = ""
    @Published var selectedIndex = 0

    let store: ClipboardStore
    let onPaste: (ClipboardItem) -> Void
    let onClose: () -> Void

    init(store: ClipboardStore, onPaste: @escaping (ClipboardItem) -> Void, onClose: @escaping () -> Void) {
        self.store = store
        self.onPaste = onPaste
        self.onClose = onClose
    }

    var results: [ClipboardItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(store.items.prefix(60)) }
        return store.items.filter { item in
            item.title.lowercased().contains(q)
                || (item.text ?? "").lowercased().contains(q)
                || (item.filePaths ?? []).joined(separator: " ").lowercased().contains(q)
                || (item.ocrText ?? "").lowercased().contains(q)
                || (store.favorite(for: item.id)?.tag ?? "").lowercased().contains(q)
        }
    }

    func pasteSelected() {
        let list = results
        guard !list.isEmpty else { return }
        let index = min(max(selectedIndex, 0), list.count - 1)
        onPaste(list[index])
    }

    func move(_ delta: Int) {
        let count = results.count
        guard count > 0 else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), count - 1)
    }
}

struct FloatingSearchView: View {
    @ObservedObject var model: SearchModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                TextField("搜索历史、文件名、收藏标签…", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .focused($focused)
                    .onAppear { focused = true }
                if !model.query.isEmpty {
                    Button {
                        model.query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider().opacity(0.3)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(model.results.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 10) {
                            Image(systemName: item.kind == .image ? "photo"
                                  : item.kind == .files ? "folder" : "doc.text")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                Text(item.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            if let tag = model.store.favorite(for: item.id)?.tag {
                                Text(tag)
                                    .font(.system(size: 10))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                            }
                            if let slot = model.store.slotNumber(for: item.id) {
                                Text("\(slot)")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 17, height: 17)
                                    .background(Circle().fill(Color.accentColor))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(index == model.selectedIndex
                                      ? Color.accentColor.opacity(0.22) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            model.selectedIndex = index
                            model.pasteSelected()
                        }
                    }
                    if model.results.isEmpty {
                        Text("没有匹配的结果")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 50)
                    }
                }
                .padding(8)
            }

            Divider().opacity(0.3)
            HStack {
                Text("↑↓ 选择   ↵ 粘贴   Esc 关闭")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Spacer()
                Text("\(model.results.count) 条结果")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .frame(width: 560, height: 420)
        .background(VisualEffectBackground(material: .hudWindow, blending: .behindWindow))
    }
}

// MARK: - 面板窗口

final class FloatingSearchPanel: NSPanel {
    var searchModel: SearchModel?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard let model = searchModel else { return }
        switch event.keyCode {
        case 126: model.move(-1)           // 上
        case 125: model.move(1)            // 下
        case 36: model.pasteSelected()     // 回车
        case 53: model.onClose()           // Esc
        default: super.keyDown(with: event)
        }
    }
}

final class SearchWindowController {
    private let store: ClipboardStore
    private let onPaste: (ClipboardItem) -> Void
    private var panel: FloatingSearchPanel?
    private var previousApp: NSRunningApplication?

    init(store: ClipboardStore, onPaste: @escaping (ClipboardItem) -> Void) {
        self.store = store
        self.onPaste = onPaste
    }

    func show() {
        if panel == nil {
            let p = FloatingSearchPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
                                        styleMask: [.borderless, .fullSizeContentView],
                                        backing: .buffered, defer: false)
            p.isFloatingPanel = true
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.animationBehavior = .none

            let model = SearchModel(store: store, onPaste: { [weak self] item in
                self?.paste(item)
            }, onClose: { [weak self] in
                self?.close()
            })
            let root = NSHostingController(rootView: FloatingSearchView(model: model))
            root.view.appearance = NSAppearance(named: .vibrantLight)
            root.view.wantsLayer = true
            root.view.layer?.backgroundColor = NSColor.clear.cgColor
            p.contentViewController = root
            p.searchModel = model
            panel = p
        }
        previousApp = NSWorkspace.shared.frontmostApplication
        panel?.searchModel?.query = ""
        panel?.searchModel?.selectedIndex = 0
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        panel?.orderOut(nil)
        previousApp?.activate(options: [.activateIgnoringOtherApps])
    }

    private func paste(_ item: ClipboardItem) {
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            self.onPaste(item)
        }
    }
}
