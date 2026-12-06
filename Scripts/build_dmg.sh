#!/bin/zsh
set -euo pipefail

# 构建 Intel 与 Apple Silicon 两套独立 App 与 dmg
# 在独立 dist/ 目录构建，不触碰项目根目录的 ClipboardDock.app（避免授权失效）

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX13.3.sdk"
[ -d "$SDK" ] || SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

DIST="$ROOT/dist"
BUILD="$DIST/build"
DMGS="$DIST/dmg"
mkdir -p "$BUILD" "$DMGS"

SOURCES=("$ROOT"/Sources/*.swift)
FRAMEWORKS=(-framework Cocoa -framework SwiftUI -framework Combine \
            -framework ApplicationServices -framework CoreGraphics \
            -framework Vision -framework UniformTypeIdentifiers)

build_app() {
  local arch="$1"
  local target="$2"
  local label="$3"
  local app="$BUILD/ClipboardDock-$label.app"

  echo "==> [$label] 编译 $arch"
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  swiftc -O -sdk "$SDK" -target "$target" "${SOURCES[@]}" \
    -o "$app/Contents/MacOS/ClipboardDock" "${FRAMEWORKS[@]}"

  echo "==> [$label] 组装 App Bundle"
  cp "$ROOT/Info.plist" "$app/Contents/Info.plist"
  cp "$ROOT/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"

  printf '\n' > /dev/null
  echo "==> [$label] App 完成: $app"
}

make_dmg() {
  local label="$1"
  local display="$2"
  local app="$BUILD/ClipboardDock-$label.app"
  local dmg="$DMGS/ClipboardDock-$label.dmg"
  local stage="$DIST/stage-$label"

  echo "==> [$display] 准备 dmg 内容"
  rm -rf "$stage"
  mkdir -p "$stage"
  cp -a "$app" "$stage/ClipboardDock.app"
  ln -s /Applications "$stage/Applications"

  echo "==> [$display] 生成 dmg"
  rm -f "$dmg"
  hdiutil create -volname "ClipboardDock $display" \
    -srcfolder "$stage" -ov -format UDZO "$dmg" >/dev/null

  echo "==> [$display] dmg 完成: $dmg"
}

build_app "Intel" "x86_64-apple-macosx13.0" "Intel"
build_app "Apple Silicon" "arm64-apple-macosx13.0" "AppleSilicon"

make_dmg "Intel" "Intel"
make_dmg "AppleSilicon" "Apple Silicon"

echo ""
echo "========== 全部完成 =========="
ls -lh "$DMGS"/*.dmg
