<div align="center">
<p align="center">
  <img src="docs/screenshots/appicon.png" width="96" alt="ClipboardDock icon" />
</p>
  <h1>ClipboardDock — a clipboard tool for your Mac menu bar</h1>
  <p><strong>What you copy deserves to live longer than the next ⌘V</strong></p>
  <p>Automatic history · numbered slots · OCR / table / path conversion · folder-based sync across Macs</p>
  <p><em>Clipboard + Dock: a clipboard dock that lives in your menu bar. Native AppKit + SwiftUI, macOS 13+.</em></p>
  <p><a href="README.md">简体中文</a> · <strong>English</strong></p>
</div>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-1D1D1F" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-5-F05138" alt="Swift 5">
  <img src="https://img.shields.io/badge/AppKit%20%2B%20SwiftUI-native-0A84FF" alt="AppKit + SwiftUI">
  <img src="https://img.shields.io/badge/arm64%20%2B%20x86__64-30D158" alt="Intel and Apple Silicon builds">
  <img src="https://img.shields.io/badge/no-3rd--party-deps-8B5CF6" alt="No third-party dependencies">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/hero-dark.svg">
    <img src="assets/hero.svg" width="100%" alt="ClipboardDock: history panel, numbered slots and floating search">
  </picture>
</p>

ClipboardDock is a menu-bar clipboard tool for macOS. It stays out of the way — no pop-ups, no focus stealing — quietly remembering the text, images, files and folders you copy. Frequently used items park in nine numbered slots, two keystrokes away. A frosted-glass panel, floating search, image OCR, table-to-CSV conversion, path-to-code conversion and cross-device sync are all there when you need them.

- Native AppKit + SwiftUI, macOS 13+; no Xcode project required — build with `swiftc` from the command line
- Menu-bar-only app (`LSUIElement`): no Dock icon
- Records only three kinds of content — text, images, files and folders; nothing is uploaded and no network access is needed
- Left-click the menu bar icon for history; right-click for the actions menu

## Where the name comes from

**ClipboardDock = Clipboard + Dock (a berth).**

- **Clipboard**: it works with the system clipboard you hit `⌘C` / `⌘V` on every day — no parallel clipboard, no changed system behaviour.
- **Dock**: frequently used items berth at numbered slots. Slots 1–9 stay put, ready to be picked up.
- The whole app lives in the menu bar, like a little duty office at the dock — you only walk over when you need it.

## Three content types, recorded automatically

ClipboardDock checks the system clipboard every 0.2 seconds and recognises three kinds of content, in priority order:

<p align="center">
  <img src="assets/hero.svg" width="100%" alt="Text, image and file entries in the history panel">
</p>

- **Text**: the full text is saved; the history shows the first line and a character count
- **Images**: TIFF and PNG are normalised to PNG and stored in `Images/`, at their original resolution
- **Files and folders**: absolute paths are saved; multiple items are recorded as a group

Every entry carries a timestamp and the name of the app it came from. Content fingerprints deduplicate entries, so copying the same text twice doesn't produce two identical rows. When ClipboardDock writes to the clipboard itself (for example when pasting from a slot), that change is skipped so it never pollutes your history.

## Numbered slots

Slots 1–9 are the fastest path through ClipboardDock: copy something, tap two shortcuts, and it is pinned. Any time later, two more keystrokes paste it back.

- `⌘C`, then `⌘number` within 2 seconds → store the copied content in that slot
- `⌘V`, then `⌘number` within 2 seconds → paste from that slot
- Slot assignments are persisted separately and survive "Clear history"
- The right-click menu bar menu also offers "Save current content to slot" / "Paste from slot"

> A bare `⌘number` is never intercepted, so browser tab switching keeps working. You need to press `⌘C` or `⌘V` first to open the 2-second window.

## Floating search

`⌘⇧K` opens a centred frosted-glass search panel. Start typing and results filter immediately:

- Searches full text, entry titles, file paths, image OCR results and favourite tags
- `↑` `↓` to choose, `↵` to paste directly, `Esc` to close and return to your previous app
- Each result shows its slot number and favourite tag, so you can find things without scrolling the history

## Handy extras

Right-click any history entry to do these without leaving the app:

### Plain-text paste

`⌘⇧V` strips rich-text formatting from the current clipboard before pasting. Styling copied from web pages and PDFs does not follow.

### Image OCR

Choose "Recognise text" on an image entry. macOS Vision recognises Simplified Chinese and English fully offline. The result is saved as a new text entry and cached on the original image entry.

### Table to CSV

Right-click a table copied from a web page, PDF or Excel and "Parse as table" detects four formats:

- HTML tables (`<table>` / `<tr>`)
- Markdown tables (`| ... |`)
- Tab-separated text (TSV)
- Whitespace-aligned columns

The preview window lets you export CSV or generate `pandas.DataFrame` / `R data.frame` code, with row and column counts shown up front.

### Path to code

Right-click a file entry and choose "Path to code" for four output formats:

| Format | Example |
| --- | --- |
| R string | `r"/Users/ac/data/file.dta"` |
| Python Path | `Path("/Users/ac/data/file.dta")` |
| POSIX path | `/Users/ac/data/file.dta` |
| Relative path | `data/file.dta` (relative to the project root in settings) |

### Favourites and tags

Favourite any entry under a custom tag. Switch to the "Favourites" tab in the history panel and filter by tag. Deleting an entry also removes its favourites and slot assignments.

### History export and cross-device sync

- The right-click menu bar menu exports history to CSV or Markdown (including tags, slot numbers and source apps)
- In "Sync & path settings…", pick a sync directory (iCloud Drive / Dropbox / OneDrive / any folder). Point multiple Macs at the same directory to sync history, slots, favourites and images
- Sync uses a JSON snapshot with a `deviceID` and timestamps, checked every 3 seconds. Images are mirrored in both directions, with no Apple developer signature or iCloud entitlement required

## Interaction cheat sheet

| What you want | How to do it |
| --- | --- |
| Open the history panel | Left-click the menu bar icon |
| Open the actions menu | Right-click the menu bar icon |
| Store in a slot | `⌘C`, then `⌘number` within 2 seconds |
| Paste from a slot | `⌘V`, then `⌘number` within 2 seconds |
| Plain-text paste | `⌘⇧V` |
| Floating search | `⌘⇧K`, then `↑` `↓`, `↵` to paste, `Esc` to close |
| Copy / paste | `⌘C` / `⌘V` (unchanged system behaviour) |
| Paste a history entry | Click the entry in the panel |
| More actions | Right-click an entry: paste, plain text, save to slot, favourite, OCR, table, path, delete |

## Permissions

History, OCR, export and sync need **no permissions at all**. Global shortcuts need two grants; a setup window appears on first launch with a button that opens Settings:

1. **Accessibility** — synthesises `⌘V` so the foreground app performs the paste
2. **Input Monitoring** — observes the digit after `⌘C` / `⌘V` (`⌘⇧V` and `⌘⇧K` are registered as system hot keys and do not depend on this)

Restart the app after granting permission.

## Data and state

Everything lives in one local folder as plain JSON and PNG files:

```
~/Library/Application Support/ClipboardDock/
├── history.json      history entries
├── slots.json        slots 1–9
├── favorites.json    favourites and tags
├── settings.json     sync directory, project root
└── Images/           image PNG files
```

"Clear history" keeps slots and favourites by default. Orphaned images are pruned on quit. Copy the whole folder to another Mac to bring your layout and data along.

## Build and run

macOS 13+ with Command Line Tools — a full Xcode install is not needed:

```bash
cd /path/to/ClipboardDock
./Scripts/build.sh        # compile + assemble ClipboardDock.app
open ClipboardDock.app
```

The script runs this `swiftc` command:

```bash
swiftc -O Sources/*.swift -o ClipboardDock \
  -framework Cocoa -framework SwiftUI -framework Combine \
  -framework ApplicationServices -framework CoreGraphics -framework Carbon \
  -framework Vision -framework UniformTypeIdentifiers
```

Package installers (one for Intel, one for Apple Silicon, each with a "drag into Applications" shortcut):

```bash
./Scripts/build_dmg.sh
# dist/dmg/ClipboardDock-Intel.dmg
# dist/dmg/ClipboardDock-AppleSilicon.dmg
```

Regenerate the icon:

```bash
cd Scripts
swiftc -O generate_icon.swift -o gen_icon
./gen_icon ../Resources/AppIcon.iconset
iconutil -c icns ../Resources/AppIcon.iconset -o ../Resources/AppIcon.icns
```

> Builds are ad-hoc signed. Recompiling the binary invalidates system permissions — you will need to grant Accessibility and Input Monitoring again. Replacing only the icon resource does not affect authorisation.

## Implementation notes

<details>
<summary>Code structure (about 2,700 lines of Swift)</summary>

- `main.swift` / `AppDelegate.swift` — entry point, menu bar icon and right-click menu, action wiring, toasts, permission onboarding; left-click opens the panel, right-click opens the menu
- `ClipboardMonitor.swift` — polls `NSPasteboard.changeCount` every 0.2 s, reads files → images → text in that order, deduplicates by fingerprint and skips writes made by the app itself
- `ClipboardStore.swift` — JSON persistence for history, slots, favourites and settings; encoding and disk writes run on a background serial queue so the main thread never stalls long enough to time out the event tap; contains sync snapshot and merge logic
- `HotkeyManager.swift` — a `CGEventTap` on a dedicated thread observes the digit after `⌘C` / `⌘V`; `⌘V` is swallowed for only 140 ms and a normal paste is synthesised immediately if no digit follows; `⌘⇧V` / `⌘⇧K` are Carbon system hot keys and do not need Input Monitoring
- `PasteService.swift` — writes an entry to the clipboard and synthesises `⌘V` so the foreground app performs the real paste
- `TextServices.swift` — plain-text paste, path-to-code in four formats, history export to CSV / Markdown
- `TableParser.swift` — HTML / Markdown / TSV / whitespace-aligned table detection, producing CSV, `pandas.DataFrame` and `data.frame` code
- `OCRService.swift` — Vision `VNRecognizeTextRequest` with `zh-Hans` + `en-US`, fully offline
- `SyncService.swift` — a `ClipboardDock/sync.json` snapshot in the chosen directory, with `deviceID` and timestamps to avoid loops and two-way image mirroring
- `FloatingSearch.swift` — custom `NSPanel` search window, SwiftUI list plus keyboard navigation
- `Views.swift` / `AuxViews.swift` — frosted-glass main panel (history / favourites, context menus, permission onboarding), table preview and sync settings
- `assets/hero.svg` + `assets/hero-dark.svg` — README header art, switching with GitHub's colour scheme

</details>

## Known limitations

- Global shortcuts need Accessibility and Input Monitoring grants; managed Macs may not allow them
- Only three kinds of clipboard content are kept; rich-text styling and link metadata are not saved
- Sync is last-write-wins: if two Macs change slots or favourites at the same time, the newer snapshot wins
- The `⌘number` shortcut only works inside the 2-second window after `⌘C` / `⌘V`, to avoid breaking browser tab switching
- DMGs are ad-hoc signed — if macOS says the developer cannot be verified on first launch, right-click → "Open"

## Credits

- Visual feel comes from macOS `NSVisualEffectView` and the system frosted glass
- Source and build scripts: see `Sources/` and `Scripts/` in this repository
