import SwiftUI
import AppKit

// MARK: - 表格解析预览

struct TablePreviewView: View {
    let table: ParsedTable
    let onCopy: (String) -> Void
    let onSaveCSV: (String) -> Void
    @State private var mode = 0

    private var csv: String { TableParser.csv(table) }
    private var content: String {
        switch mode {
        case 1: return TableParser.pythonCode(table)
        case 2: return TableParser.rCode(table)
        default: return csv
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Label("表格解析结果", systemImage: "tablecells")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text("\(table.rows.count) 行 × \(table.rows.first?.count ?? 0) 列 · \(table.source)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Picker("", selection: $mode) {
                Text("CSV").tag(0)
                Text("Python").tag(1)
                Text("R").tag(2)
            }
            .pickerStyle(.segmented)
            .frame(width: 280)

            TextEditor(text: .constant(content))
                .font(.system(size: 12, design: .monospaced))
                .frame(minHeight: 260)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))

            HStack {
                Text("保存文件使用 CSV 格式")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("保存为 CSV…") { onSaveCSV(csv) }
                    .controlSize(.small)
                Button("复制内容") { onCopy(content) }
                    .controlSize(.small)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 620, height: 440)
        .background(VisualEffectBackground(material: .hudWindow, blending: .behindWindow))
    }
}

// MARK: - 设置

struct SettingsView: View {
    @ObservedObject var store: ClipboardStore
    let onDone: () -> Void
    let onSyncChanged: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("设置", systemImage: "gearshape")
                .font(.system(size: 15, weight: .semibold))

            Group {
                Text("跨设备同步目录")
                    .font(.system(size: 12, weight: .medium))
                Text("选择 iCloud Drive、Dropbox、OneDrive 或任意文件夹。多台 Mac 指向同一目录即可同步历史、槽位、收藏与图片。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack {
                    Text(store.syncDirectory ?? "未设置")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("选择…") { chooseDirectory(isSync: true) }
                        .controlSize(.small)
                    if store.syncDirectory != nil {
                        Button("清除") {
                            store.syncDirectory = nil
                            store.saveSettings()
                        }
                        .controlSize(.small)
                    }
                }
            }

            Divider().opacity(0.3)

            Group {
                Text("项目根目录")
                    .font(.system(size: 12, weight: .medium))
                Text("用于「路径转代码 → 相对路径」的基准目录。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack {
                    Text(store.projectRoot ?? "未设置（默认使用用户主目录）")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("选择…") { chooseDirectory(isSync: false) }
                        .controlSize(.small)
                }
            }

            Spacer(minLength: 4)

            HStack {
                Spacer()
                Button("完成") { onDone() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 470, height: 300)
        .background(VisualEffectBackground(material: .hudWindow, blending: .behindWindow))
    }

    private func chooseDirectory(isSync: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "选择"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            DispatchQueue.main.async {
                if isSync {
                    store.syncDirectory = url.path
                    onSyncChanged()
                } else {
                    store.projectRoot = url.path
                }
                store.saveSettings()
            }
        }
    }
}
