#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
APP="$ROOT/ClipboardDock.app"
SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX13.3.sdk"
[ -d "$SDK" ] || SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"

mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 编译 Swift 源码"
swiftc -O \
  -sdk "$SDK" \
  -target x86_64-apple-macosx13.0 \
  "$ROOT"/Sources/*.swift \
  -o "$BUILD/ClipboardDock" \
  -framework Cocoa -framework SwiftUI -framework Combine \
  -framework ApplicationServices -framework CoreGraphics -framework Carbon \
  -framework Vision -framework UniformTypeIdentifiers

echo "==> 组装 App Bundle"
cp "$BUILD/ClipboardDock" "$APP/Contents/MacOS/ClipboardDock"
cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> 完成: $APP"
