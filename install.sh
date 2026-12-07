#!/bin/bash
# SunstillLike 本地安装脚本
# 原理：在本机用 xcodebuild 编译，产物不经过下载，因此没有 com.apple.quarantine 隔离属性，
# Gatekeeper 不会拦截 —— 无需开发者签名，也无需 Apple 公证。
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$SCRIPT_DIR/SunstillLike.xcodeproj"
BUILD_DIR="$SCRIPT_DIR/.build"
APP="$BUILD_DIR/Build/Products/Release/SunstillLike.app"
SAVER="$BUILD_DIR/Build/Products/Release/SunstillSaver.saver"

echo "==> 检查 Xcode"
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "错误：未找到 xcodebuild，请先安装 Xcode"; exit 1
fi
xcodebuild -version | head -2

echo "==> 编译 SunstillLike（本地编译，无 quarantine）"
xcodebuild -project "$PROJECT" -scheme SunstillLike \
  -configuration Release -derivedDataPath "$BUILD_DIR" \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_ALLOWED=NO build >/dev/null
xcodebuild -project "$PROJECT" -scheme SunstillSaver \
  -configuration Release -derivedDataPath "$BUILD_DIR" \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_ALLOWED=NO build >/dev/null

if [ ! -d "$APP" ] || [ ! -d "$SAVER" ]; then
  echo "错误：编译产物缺失"; exit 1
fi

# 再次确认没有隔离属性（双保险）
xattr -dr com.apple.quarantine "$APP" "$SAVER" 2>/dev/null || true

echo "==> 安装 App 到 /Applications"
rm -rf "/Applications/SunstillLike.app"
cp -R "$APP" /Applications/

echo "==> 安装屏保到 ~/Library/Screen Savers"
mkdir -p "$HOME/Library/Screen Savers"
rm -rf "$HOME/Library/Screen Savers/SunstillSaver.saver"
cp -R "$SAVER" "$HOME/Library/Screen Savers/"

echo "==> 完成"
echo "  App:   /Applications/SunstillLike.app"
echo "  屏保:  ~/Library/Screen Savers/SunstillSaver.saver"
echo "  打开 /Applications/SunstillLike.app 后菜单栏出现太阳图标即可使用；"
echo "  屏保可在 系统设置 → 墙纸 → 屏幕保护程序 中选择。"
