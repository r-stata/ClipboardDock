import SwiftUI
import AppKit

/// 集中传递历史条目的各种操作，避免闭包参数过长。
struct HistoryActions {
    let paste: (ClipboardItem) -> Void
    let pastePlain: (ClipboardItem) -> Void
    let assign: (Int, ClipboardItem) -> Void
    let favorite: (ClipboardItem, String) -> Void
    let unfavorite: (ClipboardItem) -> Void
    let ocr: (ClipboardItem) -> Void
    let table: (ClipboardItem) -> Void
    let path: (ClipboardItem, PathFormat) -> Void
}

/// 把 NSVisualEffectView 包装成 SwiftUI 背景，实现真正的 macOS 磨砂玻璃
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = .active
        view.isEmphasized = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blending
    }
}

// MARK: - 缩略图

struct ItemThumbnail: View {
    let item: ClipboardItem
    let store: ClipboardStore
    @State private var nsImage: NSImage?

    var body: some View {
        Group {
            if let img = nsImage {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color.accentColor.opacity(0.16))
                    Text(item.kind == .text ? "T" : "◇")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .frame(width: 42, height: 42)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
        )
        .onAppear(perform: load)
        .onChange(of: item.id) { _ in load() }
    }

    private func load() {
        switch item.kind {
        case .text: nsImage = nil
        case .image:
            if let data = store.imageData(for: item) { nsImage = NSImage(data: data) }
        case .files:
            if let path = item.filePaths?.first { nsImage = NSWorkspace.shared.icon(forFile: path) }
        }
    }
}

// MARK: - 历史行

struct HistoryRow: View {
    let item: ClipboardItem
    let store: ClipboardStore
    let actions: HistoryActions

    private var isFavorite: Bool { store.isFavorite(item.id) }
    private var slot: Int? { store.slotNumber(for: item.id) }

    var body: some View {
        HStack(spacing: 10) {
            ItemThumbnail(item: item, store: store)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                HStack(spacing: 6) {
                    Text(item.contentDescription)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("·")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                    Text(item.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if let tag = store.favorite(for: item.id)?.tag {
                Text(tag)
                    .font(.system(size: 10))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.accentColor.opacity(0.2)))
                    .lineLimit(1)
            }
            if let slot {
                Text("\(slot)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.accentColor))
            }
            Button { actions.paste(item) } label: {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("粘贴此条")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
        .contentShape(Rectangle())
        .onTapGesture { actions.paste(item) }
        .contextMenu(ContextMenu {
            Group {
                Button("粘贴") { actions.paste(item) }
                Button("以纯文本粘贴") { actions.pastePlain(item) }
                Divider()
                Menu("存入槽位") {
                    ForEach(1...9, id: \.self) { n in
                        Button("槽位 \(n)") { actions.assign(n, item) }
                    }
                }
            }
            Group {
                Menu(isFavorite ? "已收藏 · 修改标签" : "收藏到标签") {
                    ForEach(store.allTags, id: \.self) { tag in
                        Button(tag) { actions.favorite(item, tag) }
                    }
                    if !store.allTags.isEmpty { Divider() }
                    Button("新建标签…") {
                        if let tag = askTag() { actions.favorite(item, tag) }
                    }
                }
                if isFavorite {
                    Button("取消收藏") { actions.unfavorite(item) }
                }
                Divider()
            }
            Group {
                if item.kind == .image {
                    Button("识别图片文字 (OCR)") { actions.ocr(item) }
                }
                if item.kind == .text {
                    Button("解析为表格 / CSV") { actions.table(item) }
                }
                if item.kind == .files {
                    Menu("路径转代码") {
                        ForEach(PathFormat.allCases) { format in
                            Button(format.label) { actions.path(item, format) }
                        }
                    }
                }
            }
            Group {
                Divider()
                Button("删除", role: .destructive) { store.remove(id: item.id) }
            }
        })
    }

    private func askTag() -> String? {
        let alert = NSAlert()
        alert.messageText = "收藏标签"
        alert.informativeText = "输入一个标签名，例如：常用、回归命令、城市代码"
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 230, height: 24))
        field.stringValue = "常用"
        alert.accessoryView = field
        return alert.runModal() == .alertFirstButtonReturn ? field.stringValue : nil
    }
}

// MARK: - 主界面

struct ContentView: View {
    @ObservedObject var store: ClipboardStore
    let actions: HistoryActions
    let onExport: (ExportFormat) -> Void
    let onSettings: () -> Void

    @State private var query = ""
    @State private var tab = 0
    @State private var selectedTag: String?
    @Environment(\.openURL) private var openURL

    private var baseItems: [ClipboardItem] {
        if tab == 0 { return store.items }
        let favItems = store.favorites.compactMap { store.item(withID: $0.itemID) }
        guard let tag = selectedTag else { return favItems }
        return favItems.filter { store.favorite(for: $0.id)?.tag == tag }
    }

    private var filtered: [ClipboardItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return baseItems }
        return baseItems.filter { item in
            item.title.lowercased().contains(q)
                || (item.text ?? "").lowercased().contains(q)
                || (item.filePaths ?? []).joined(separator: " ").lowercased().contains(q)
                || (store.favorite(for: item.id)?.tag ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("剪切板历史", systemImage: "clipboard")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text("\(store.items.count) 条")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Button { onExport(.csv) } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("导出历史")
                Button { onSettings() } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("同步与路径设置")
                Button { store.clearHistory(keepSlots: true) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("清空历史（保留槽位与收藏）")
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            Picker("", selection: $tab) {
                Text("历史").tag(0)
                Text("收藏 \(store.favorites.count)").tag(1)
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .padding(.horizontal, 14)
            .padding(.bottom, 8)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                TextField("搜索文本、文件名、标签…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.09)))
            .padding(.horizontal, 14)
            .padding(.bottom, tab == 1 ? 7 : 10)

            if tab == 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        tagChip(title: "全部", tag: nil)
                        ForEach(store.allTags, id: \.self) { tag in
                            tagChip(title: tag, tag: tag)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }

            HStack(spacing: 5) {
                ForEach(1...9, id: \.self) { n in
                    let item = store.item(in: n)
                    let assigned = item != nil
                    Button { if let item { actions.paste(item) } } label: {
                        VStack(spacing: 2) {
                            Text("\(n)")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                            Rectangle()
                                .fill(assigned ? Color.accentColor : Color.white.opacity(0.2))
                                .frame(height: 2)
                        }
                        .frame(width: 30, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(assigned ? Color.accentColor.opacity(0.18) : Color.white.opacity(0.05))
                        )
                    }
                    .buttonStyle(.plain)
                    .help(item?.title ?? "槽位 \(n) 为空")
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            Divider().opacity(0.25)

            ScrollView {
                LazyVStack(spacing: 6) {
                    if filtered.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: tab == 1 ? "bookmark" : "doc.text.magnifyingglass")
                                .font(.system(size: 28))
                                .foregroundStyle(.tertiary)
                            Text(tab == 1 ? "还没有收藏" : (query.isEmpty ? "还没有复制记录" : "没有匹配的结果"))
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 50)
                    } else {
                        ForEach(filtered) { item in
                            HistoryRow(item: item, store: store, actions: actions)
                        }
                    }
                }
                .padding(10)
            }

            Divider().opacity(0.25)

            HStack {
                Text("⌘C 后 ⌘数字 存槽位 · ⌘V 后 ⌘数字 粘贴 · ⌘⇧K 搜索")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("权限设置") {
                    openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
                }
                .buttonStyle(.plain)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: 430, height: 580)
        .background(VisualEffectBackground(material: .hudWindow, blending: .behindWindow))
    }

    private func tagChip(title: String, tag: String?) -> some View {
        Button { selectedTag = tag } label: {
            Text(title)
                .font(.system(size: 11))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(selectedTag == tag
                                   ? Color.accentColor.opacity(0.28) : Color.white.opacity(0.07))
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
}

// MARK: - 首次启动引导

struct OnboardingView: View {
    let onDone: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "hand.wave")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.accentColor)
                Text("欢迎使用 ClipboardDock")
                    .font(.system(size: 16, weight: .semibold))
            }

            Text("常驻菜单栏的剪切板工具。为了让编号快捷键、纯文本粘贴与悬浮搜索生效，需要授予两项权限：")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                permissionRow(
                    icon: "hand.raised",
                    title: "辅助功能（Accessibility）",
                    detail: "用于合成 ⌘V 粘贴动作"
                ) {
                    openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
                permissionRow(
                    icon: "keyboard",
                    title: "输入监控（Input Monitoring）",
                    detail: "用于监听 ⌘C / ⌘V / ⌘⇧V / ⌘⇧K"
                ) {
                    openURL(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
                }
            }

            Text("授权后请重新打开本 App。历史记录、OCR 与导出功能无需权限即可使用。")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)

            HStack {
                Spacer()
                Button("完成") { onDone() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 420)
        .background(VisualEffectBackground(material: .hudWindow, blending: .behindWindow))
    }

    private func permissionRow(icon: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .frame(width: 26)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("打开设置", action: action)
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.07)))
    }
}
