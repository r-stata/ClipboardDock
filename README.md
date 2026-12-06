<div align="center">
<p align="center">
  <img src="docs/screenshots/appicon.png" width="96" alt="ClipboardDock 图标" />
</p>
  <h1>ClipboardDock：菜单栏里的剪切板工具～</h1>
  <p><strong>复制过的东西不该只活在下一次 ⌘V 之前</strong></p>
  <p>历史自动留存 · 数字槽位一键取用 · OCR / 表格 / 路径转代码 · 多机文件夹同步</p>
  <p><em>Clipboard + Dock：常驻菜单栏的剪切板停靠站。Native AppKit + SwiftUI, macOS 13+, lives in the menu bar.</em></p>
  <p><strong>简体中文</strong> · <a href="README.en.md">English</a></p>
</div>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-1D1D1F" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-5-F05138" alt="Swift 5">
  <img src="https://img.shields.io/badge/AppKit%20%2B%20SwiftUI-native-0A84FF" alt="AppKit + SwiftUI">
  <img src="https://img.shields.io/badge/arm64%20%2B%20x86__64-30D158" alt="Intel 与 Apple Silicon 双架构">
  <img src="https://img.shields.io/badge/no-3rd--party-deps-8B5CF6" alt="无第三方依赖">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.svg">
    <img src="assets/hero.svg" width="100%" alt="ClipboardDock：历史面板、编号槽位与悬浮搜索">
  </picture>
</p>

ClipboardDock 是一个常驻菜单栏的 macOS 剪切板工具。它不弹窗、不抢焦点，安静地把你复制过的文本、图片、文件与文件夹记下来；常用的内容收进 1–9 号槽位，两次按键就能取回。磨砂玻璃面板、悬浮搜索、图片 OCR、表格转 CSV、路径转代码、跨设备同步，都是顺手就能用的小工具。

- 原生 AppKit + SwiftUI，macOS 13+；无需 Xcode 工程，`swiftc` 命令行即可构建
- 纯菜单栏应用（`LSUIElement`），不占 Dock
- 只记录文本 / 图片 / 文件与文件夹三类内容，不上传、不联网
- 左键点菜单栏图标开历史面板，右键点开功能菜单

## 名字从哪来

**ClipboardDock = Clipboard（剪切板）+ Dock（停靠站）。**

- **Clipboard**：它管的就是你每天按 `⌘C` / `⌘V` 的那块系统剪切板，不另起炉灶，也不改写系统行为；
- **Dock**：常用内容像船一样停靠在编号泊位上，1–9 号槽位固定不动，随取随用；
- 整个 App 停在菜单栏里，像码头上的一个小值班室——你需要时才靠过去。

## 三种内容，自动记录

ClipboardDock 每 0.2 秒检查一次系统剪切板的变化，按优先级识别三类内容：

<p align="center">
  <img src="assets/hero.svg" width="100%" alt="历史面板中的文本、图片与文件条目">
</p>

- **文本**：保存全文，历史里显示首行摘要与字符数
- **图片**：TIFF / PNG 统一转成 PNG 存到 `Images/`，保留原图
- **文件与文件夹**：保存绝对路径，复制多个时整组记录

每条历史都带上时间和来源应用名称，并用内容指纹去重——反复复制同一段文字不会产生一串重复条目。App 自己写入剪贴板（比如从槽位粘贴）时会自动跳过记录，不会污染历史。

## 编号槽位

1–9 号槽位是 ClipboardDock 最快的一条路：先复制，再按两下快捷键，内容就固定住了；之后任何时候按两下就能贴出来。

- `⌘C` 后 2 秒内按 `⌘数字` → 把刚复制的内容存入槽位
- `⌘V` 后 2 秒内按 `⌘数字` → 从该槽位粘贴
- 槽位映射单独持久化，清空历史也不会丢
- 菜单栏右键菜单里也能直接「保存当前内容到槽位」/「从槽位粘贴」

> 单独的 `⌘数字` 不会被劫持，浏览器切换标签页照常工作。需要先按 `⌘C` 或 `⌘V` 进入 2 秒窗口。

## 悬浮搜索

`⌘⇧K` 唤起一块居中的磨砂玻璃搜索面板，输入即过滤：

- 可搜文本全文、条目标题、文件路径、图片 OCR 结果和收藏标签
- `↑` `↓` 选择，`↵` 直接粘贴，`Esc` 关闭并回到原来的应用
- 每条结果右侧标出所属槽位和收藏标签，找东西不用翻历史

## 顺手的小工具

在历史条目上右键，可以直接完成这些事，不用跳到别的 App：

### 纯文本粘贴

`⌘⇧V`：把当前剪贴板里的富文本剥成纯文本再粘贴，网页和 PDF 复制来的样式不会跟过来。

### 图片 OCR

对图片条目选「识别图片文字」，用 macOS Vision 框架离线识别，支持简体中文和英文，结果作为一条新的文本历史保存，也会缓存到原图片条目上。

### 表格转 CSV

从网页、PDF 或 Excel 复制的表格文本，右键「解析为表格」会自动识别四种格式：

- HTML 表格（`<table>` / `<tr>`）
- Markdown 表格（`| ... |`）
- 制表符分隔（TSV）
- 空白对齐的多列文本

预览窗口里可以切换导出 CSV、生成 `pandas.DataFrame` 代码或 `R data.frame` 代码，列数行数一目了然。

### 路径转代码

选中的文件条目右键「路径转代码」，支持四种格式：

| 格式 | 输出示例 |
| --- | --- |
| R 字符串 | `r"/Users/ac/data/file.dta"` |
| Python Path | `Path("/Users/ac/data/file.dta")` |
| POSIX 路径 | `/Users/ac/data/file.dta` |
| 相对路径 | `data/file.dta`（以设置里的项目根目录为基准） |

### 收藏与标签

任意条目可收藏到自定义标签，历史面板顶部切换到「收藏」页签，按标签筛选。删除条目时对应的收藏和槽位会一起清理。

### 历史导出与跨设备同步

- 菜单栏右键可把历史导出为 CSV 或 Markdown（含标签、槽位、来源应用信息）
- 「同步与路径设置…」里指定一个同步目录（iCloud Drive / Dropbox / OneDrive / 任意文件夹），多台 Mac 指向同一目录即可同步历史、槽位、收藏与图片
- 同步基于带 `deviceID` 和时间戳的 JSON 快照，每 3 秒检查一次；图片双向补齐，不依赖 Apple 开发者签名或 iCloud 权限

## 交互一览

| 想做什么 | 怎么做 |
| --- | --- |
| 打开历史面板 | 左键点击菜单栏图标 |
| 打开功能菜单 | 右键点击菜单栏图标 |
| 存槽位 | `⌘C` 后 2 秒内按 `⌘数字` |
| 从槽位粘贴 | `⌘V` 后 2 秒内按 `⌘数字` |
| 纯文本粘贴 | `⌘⇧V` |
| 悬浮搜索 | `⌘⇧K`，`↑` `↓` 选择，`↵` 粘贴，`Esc` 关闭 |
| 复制 / 粘贴 | `⌘C` / `⌘V`（系统原行为，不改变） |
| 粘贴历史条目 | 在面板中单击条目 |
| 更多操作 | 在条目上右键：粘贴、纯文本、存槽位、收藏、OCR、表格、路径、删除 |

## 权限

历史记录、OCR、导出与同步功能**不需要任何权限**。全局快捷键需要两项授权，首次启动会弹出引导窗，点击「打开设置」即可跳转：

1. **辅助功能（Accessibility）** — 合成 `⌘V`，让前台应用完成粘贴
2. **输入监控（Input Monitoring）** — 监听 `⌘C` / `⌘V` 的后续数字按键（`⌘⇧V` / `⌘⇧K` 用系统热键注册，不依赖此项）

授权后重启 App 生效。

## 数据与状态

所有内容都存在一个文件夹里，纯本地 JSON 与 PNG：

```
~/Library/Application Support/ClipboardDock/
├── history.json      历史记录
├── slots.json        1–9 号槽位映射
├── favorites.json    收藏与标签
├── settings.json     同步目录、项目根目录
└── Images/           图片 PNG
```

「清空历史」默认保留槽位与收藏；退出时会清理已经没有条目引用的图片。换机器时把整个文件夹拷过去即可。

## 构建与运行

macOS 13+，只需 Command Line Tools（不需要完整 Xcode）：

```bash
cd /path/to/ClipboardDock
./Scripts/build.sh        # 编译 + 组装 ClipboardDock.app
open ClipboardDock.app
```

也可以直接用 `swiftc` 构建，脚本里就是这条命令：

```bash
swiftc -O Sources/*.swift -o ClipboardDock \
  -framework Cocoa -framework SwiftUI -framework Combine \
  -framework ApplicationServices -framework CoreGraphics -framework Carbon \
  -framework Vision -framework UniformTypeIdentifiers
```

打包成 dmg（Intel 与 Apple Silicon 各一份，内置「拖进 Applications」快捷方式）：

```bash
./Scripts/build_dmg.sh
# dist/dmg/ClipboardDock-Intel.dmg
# dist/dmg/ClipboardDock-AppleSilicon.dmg
```

重新生成图标：

```bash
cd Scripts
swiftc -O generate_icon.swift -o gen_icon
./gen_icon ../Resources/AppIcon.iconset
iconutil -c icns ../Resources/AppIcon.iconset -o ../Resources/AppIcon.icns
```

> 构建脚本产出的是 ad-hoc 签名 App。重新编译二进制会让系统授权失效，需要重新授予「辅助功能 / 输入监控」；只替换图标资源不会影响授权。

## 实现要点

<details>
<summary>点开看代码结构（约 2,700 行 Swift）</summary>

- `main.swift` / `AppDelegate.swift` — 应用入口、菜单栏图标与右键菜单、动作接线、Toast、权限引导；左键开面板、右键出菜单分别处理
- `ClipboardMonitor.swift` — 0.2 秒轮询 `NSPasteboard.changeCount`，按文件 → 图片 → 文本的顺序读取，用指纹去重，并跳过 App 自身写入
- `ClipboardStore.swift` — 历史 / 槽位 / 收藏 / 设置的 JSON 持久化；编码与落盘走后台串行队列，避免主线程阻塞导致事件监听超时；含同步快照与合并逻辑
- `HotkeyManager.swift` — `CGEventTap` 在独立线程观察 `⌘C` / `⌘V` 后的数字键；`⌘V` 只延迟 140ms 消歧，超时立即合成一次普通粘贴；`⌘⇧V` / `⌘⇧K` 用 Carbon 全局热键注册，不依赖输入监控权限
- `PasteService.swift` — 把条目写入剪贴板并合成 `⌘V`，让前台应用完成真正的粘贴
- `TextServices.swift` — 纯文本粘贴、路径转四种代码格式、历史导出为 CSV / Markdown
- `TableParser.swift` — HTML / Markdown / TSV / 空白对齐四种表格识别，生成 CSV、`pandas.DataFrame` 与 `data.frame` 代码
- `OCRService.swift` — Vision `VNRecognizeTextRequest`，`zh-Hans` + `en-US`，完全离线
- `SyncService.swift` — 指定目录里的 `ClipboardDock/sync.json` 快照，按 `deviceID` 与时间避回环，图片双向补齐
- `FloatingSearch.swift` — 自绘 `NSPanel` 悬浮搜索窗，SwiftUI 列表 + 键盘导航
- `Views.swift` / `AuxViews.swift` — 磨砂玻璃主面板（历史 / 收藏、右键菜单、权限引导）、表格预览与同步设置窗
- `assets/hero.svg` + `assets/hero-dark.svg` — README 头图，随 GitHub 深浅主题切换

</details>

## 已知限制

- 全局快捷键需要辅助功能与输入监控权限；企业管控的 Mac 上可能无法授权
- 只保留三类剪贴板内容，富文本样式、网页链接元数据等不会保存
- 同步采用「后写覆盖」：两台 Mac 同时改槽位或收藏时，以时间较新的快照为准
- 函数式快捷键里的 `⌘数字` 仅在 `⌘C` / `⌘V` 之后的 2 秒窗口内生效，避免影响浏览器的标签页切换
- dmg 为 ad-hoc 未签名，首次打开若提示「无法验证开发者」，右键 →「打开」放行即可

## 致谢

- 界面质感来自 macOS 的 NSVisualEffectView 与系统磨砂玻璃
- 源码与构建脚本：见仓库内 `Sources/` 与 `Scripts/`
