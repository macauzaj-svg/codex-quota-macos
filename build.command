#!/bin/zsh
set -eu
cd "${0:A:h}"
VERSION="$(/bin/cat VERSION)"
ARCH="${CODEX_QUOTA_ARCH:-$(/usr/bin/uname -m)}"
case "$ARCH" in arm64|x86_64) ;; *) echo "Unsupported architecture: $ARCH" >&2; exit 1 ;; esac
if [[ ! "$VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]]; then
    echo "VERSION must use major.minor.patch" >&2
    exit 1
fi
if [[ "${CODEX_QUOTA_SYNC_THEME:-0}" == "1" ]]; then
    /usr/bin/python3 Source/sync_theme.py
fi
TASK_BUILD_ROOT="$(/usr/bin/mktemp -d "${TMPDIR:-/tmp/}codex-quota.XXXXXX")"
trap '/bin/rm -rf "$TASK_BUILD_ROOT"' EXIT
RELEASE="$TASK_BUILD_ROOT/CodexQuota-macOS-$ARCH"
APP="$RELEASE/Codex 额度.app"
mkdir -p "$APP/Contents/MacOS" dist
/usr/bin/swiftc -O -swift-version 5 -target "$ARCH-apple-macos13.0" \
    Source/AstryxTheme.swift Source/EdgeDrawer.swift Source/AccountState.swift Source/main.swift \
    -o "$APP/Contents/MacOS/CodexQuota" -framework AppKit -framework SwiftUI
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>CodexQuota</string>
<key>CFBundleIdentifier</key><string>local.codex.quota-widget</string>
<key>CFBundleName</key><string>Codex 额度</string>
<key>CFBundleDisplayName</key><string>Codex 额度</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
cp LICENSE Astryx-LICENSE.txt "$RELEASE/"
cat > "$RELEASE/INSTALL.txt" <<'INSTALL'
Codex Quota for macOS

需要 macOS 13 或以上及已登录的本机 Codex CLI。
解压后打开 Codex 额度.app，也可拖入“应用程序”。每位用户使用自己的 Codex 登录。
应用为 ad-hoc 签名，未经过 Apple 公证。请核实下载来源，按系统提示处理或从源码构建。
重置按钮调用官方接口；确认后可能消费一次真实重置机会。
窗口及展示条可拖动；右键展示条可选顶部、左侧或右侧停靠。
将窗口拖到桌面内部后，展示条消失且暂停自动隐藏。
INSTALL
/usr/bin/xattr -cr "$APP"
/usr/bin/codesign --force --sign - "$APP"
/usr/bin/codesign --verify --deep --strict "$APP"
if [[ "$ARCH" == "$(/usr/bin/uname -m)" ]]; then
    /usr/bin/ditto --norsrc "$APP" "$PWD/Codex 额度.app"
    /usr/bin/xattr -cr "$PWD/Codex 额度.app"
fi
ASSET="CodexQuota-macOS-$ARCH.zip"
/usr/bin/ditto -c -k --norsrc --keepParent "$RELEASE" "$PWD/dist/$ASSET"
(cd dist && /usr/bin/shasum -a 256 "$ASSET" > "$ASSET.sha256")
/usr/bin/python3 scripts/package_source.py
echo "Built version $VERSION for $ARCH: dist/$ASSET"
