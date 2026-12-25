#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PACKAGE_DIR="$PROJECT_ROOT/MacEditor"
DERIVED_DATA="${DERIVED_DATA:-$PROJECT_ROOT/.build/mac-release}"
DIST_DIR="${DIST_DIR:-$PROJECT_ROOT/dist}"
APP_NAME="CarCanvasEditor.app"
EXECUTABLE="CarCanvasEditor"
BUNDLE_ID="${BUNDLE_ID:-com.cpatain.carcanvas.editor}"
MACOS_DEPLOYMENT_TARGET="14.0"
TARGET_ARCHS="${TARGET_ARCHS:-arm64 x86_64}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-AC_NOTARY}"

fail() { echo "错误：$*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Usage: bash scripts/build-release.sh [--unsigned] [--identity HASH] [--notary-profile PROFILE]
  --unsigned                 使用 ad-hoc 签名，不进行公证（仅本机测试）
  --identity HASH            指定 Developer ID Application 证书指纹
  --notary-profile PROFILE   notarytool 钥匙串配置名称（默认 AC_NOTARY）
  -h, --help                 显示帮助

默认分别构建 arm64 与 x86_64，输出 DMG 和 ZIP。
可通过 TARGET_ARCHS="arm64" 或 TARGET_ARCHS="x86_64" 指定架构。
EOF
}
UNSIGNED=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --unsigned) UNSIGNED=1; shift ;;
    --identity) [[ $# -ge 2 ]] || fail "--identity 缺少参数"; SIGNING_IDENTITY="$2"; shift 2 ;;
    --notary-profile) [[ $# -ge 2 ]] || fail "--notary-profile 缺少参数"; NOTARY_PROFILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) fail "未知参数：$1（使用 --help 查看帮助）" ;;
  esac
done

[[ "$(uname -s)" == Darwin ]] || fail "必须在 macOS 上运行。"
for cmd in swift xcrun codesign ditto hdiutil sips iconutil security; do
  command -v "$cmd" >/dev/null 2>&1 || fail "缺少构建工具：$cmd"
done
[[ -f "$PROJECT_ROOT/docs/app-icon.png" ]] || fail "找不到 docs/app-icon.png 应用图标。"

if [[ "$UNSIGNED" -eq 0 ]]; then
  if [[ -z "$SIGNING_IDENTITY" ]]; then
    identities="$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2}')"
    [[ -n "$identities" && "$identities" != *$'\n'* ]] || fail "请安装唯一的 Developer ID Application 证书，或使用 --identity 指定证书指纹。"
    SIGNING_IDENTITY="$identities"
  fi
  security find-identity -v -p codesigning | grep -F -- "$SIGNING_IDENTITY" | grep 'Developer ID Application:' >/dev/null || fail "无效的 Developer ID Application 证书。"
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null || fail "无法使用公证配置 $NOTARY_PROFILE，请先配置 xcrun notarytool store-credentials。"
fi

read -r -a ARCH_LIST <<< "$TARGET_ARCHS"
[[ ${#ARCH_LIST[@]} -gt 0 ]] || fail "TARGET_ARCHS 不能为空。"
for arch in "${ARCH_LIST[@]}"; do
  [[ "$arch" == arm64 || "$arch" == x86_64 ]] || fail "不支持的架构：$arch（仅支持 arm64、x86_64）。"
done

mkdir -p "$DIST_DIR" "$DERIVED_DATA"
outputs=()
for arch in "${ARCH_LIST[@]}"; do
  case "$arch" in
    arm64) triple="arm64-apple-macosx$MACOS_DEPLOYMENT_TARGET"; label="AppleSilicon" ;;
    x86_64) triple="x86_64-apple-macosx$MACOS_DEPLOYMENT_TARGET"; label="Intel" ;;
  esac
  build_dir="$DERIVED_DATA/$arch"
  app="$build_dir/$APP_NAME"
  work="$(mktemp -d "$DIST_DIR/.release.XXXXXXXX")"
  trap 'rm -rf "$work"' EXIT

  echo "[$arch 1/5] 编译 CarCanvasEditor"
  swift build --package-path "$PACKAGE_DIR" --scratch-path "$build_dir/swift" --triple "$triple" -c release
  binary="$build_dir/swift/$triple/release/$EXECUTABLE"
  [[ -x "$binary" ]] || fail "构建产物不存在：$binary"

  echo "[$arch 2/5] 组装 macOS App"
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
  install -m 755 "$binary" "$app/Contents/MacOS/$EXECUTABLE"
  cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>CFBundleExecutable</key><string>$EXECUTABLE</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>CarCanvas 壁纸编辑器</string>
  <key>CFBundleDisplayName</key><string>CarCanvas 壁纸编辑器</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION:-1.0.0}</string>
  <key>CFBundleVersion</key><string>${CURRENT_PROJECT_VERSION:-1}</string>
  <key>LSMinimumSystemVersion</key><string>$MACOS_DEPLOYMENT_TARGET</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.graphics-design</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
</dict>
</plist>
EOF
  iconset="$work/AppIcon.iconset"
  mkdir -p "$iconset"
  for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$PROJECT_ROOT/docs/app-icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$PROJECT_ROOT/docs/app-icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
  plutil -lint "$app/Contents/Info.plist" >/dev/null

  echo "[$arch 3/5] 签名并验证"
  if [[ "$UNSIGNED" -eq 1 ]]; then
    codesign --force --sign - "$app"
  else
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$app"
  fi
  codesign --verify --deep --strict --verbose=2 "$app"

  zip_path="$DIST_DIR/CarCanvas-macOS-$label.zip"
  dmg_path="$DIST_DIR/CarCanvas-macOS-$label.dmg"
  if [[ "$UNSIGNED" -eq 0 ]]; then
    echo "[$arch 4/5] 公证 App"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$work/app-notary.zip"
    xcrun notarytool submit "$work/app-notary.zip" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$work/app-notary.json"
    cat "$work/app-notary.json"
    [[ "$(/usr/bin/plutil -extract status raw -o - "$work/app-notary.json")" == Accepted ]] || fail "App 公证未通过。"
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose=2 "$app"
  else
    echo "[$arch 4/5] unsigned 模式：跳过公证"
  fi

  echo "[$arch 5/5] 生成 DMG / ZIP"
  mkdir -p "$work/dmg"
  ditto "$app" "$work/dmg/$APP_NAME"
  ln -s /Applications "$work/dmg/Applications"
  hdiutil create -volname "CarCanvas $label" -srcfolder "$work/dmg" -format UDZO "$work/release.dmg" >/dev/null
  if [[ "$UNSIGNED" -eq 0 ]]; then
    codesign --force --timestamp --sign "$SIGNING_IDENTITY" "$work/release.dmg"
    xcrun notarytool submit "$work/release.dmg" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$work/dmg-notary.json"
    cat "$work/dmg-notary.json"
    [[ "$(/usr/bin/plutil -extract status raw -o - "$work/dmg-notary.json")" == Accepted ]] || fail "DMG 公证未通过。"
    xcrun stapler staple "$work/release.dmg"
    xcrun stapler validate "$work/release.dmg"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$work/release.dmg"
  fi
  hdiutil verify "$work/release.dmg"
  ditto -c -k --sequesterRsrc --keepParent "$app" "$work/release.zip"
  mv -f "$work/release.dmg" "$dmg_path"
  mv -f "$work/release.zip" "$zip_path"
  outputs+=("$dmg_path" "$zip_path")
  rm -rf "$work"
  trap - EXIT
done

echo "打包完成："
for file in "${outputs[@]}"; do echo "  $file"; done
