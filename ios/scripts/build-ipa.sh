#!/usr/bin/env bash
# 在装有 Xcode 的 Mac 上构建未签名 IPA（可用 Sideloadly / AltStore / TrollStore 安装）。
set -euo pipefail
cd "$(dirname "$0")/.."

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "错误：没有找到 Xcode。请先安装 Xcode 16+ 并执行 sudo xcode-select -s /Applications/Xcode.app" >&2
  exit 1
fi
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "错误：没有找到 xcodegen。请先执行 brew install xcodegen" >&2
  exit 1
fi

echo "==> 生成 Xcode 工程"
xcodegen generate

echo "==> 编译 Release（arm64，未签名）"
rm -rf build Payload SimpleBlog-unsigned.ipa
set -o pipefail
xcodebuild \
  -project SimpleBlog.xcodeproj \
  -scheme SimpleBlog \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build > build.log 2>&1 || { tail -80 build.log; exit 1; }
tail -5 build.log

APP="build/Build/Products/Release-iphoneos/SimpleBlog.app"
if [ ! -d "$APP" ]; then
  echo "错误：没有找到产物 $APP" >&2
  exit 1
fi

echo "==> 打包 IPA"
mkdir -p Payload
cp -R "$APP" Payload/SimpleBlog.app
/usr/bin/zip -qry SimpleBlog-unsigned.ipa Payload
shasum -a 256 SimpleBlog-unsigned.ipa | tee SimpleBlog-unsigned.ipa.sha256

echo
echo "完成：$(pwd)/SimpleBlog-unsigned.ipa"
echo "安装方式：用 Sideloadly / AltStore 重签后安装，或 TrollStore 直接安装。"
