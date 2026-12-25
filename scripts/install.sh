#!/usr/bin/env bash
# Build, development-sign and install CarCanvas on a trusted physical iOS device.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
TEAM="${CARCANVAS_TEAM_ID:-92F276A28J}"
GROUP="${CARCANVAS_APP_GROUP:-group.cpatain.carcanvas}"
BUNDLE="${CARCANVAS_BUNDLE_ID:-com.cpatain.carcanvas}"
DEVICE=""
CONFIG=Debug
LAUNCH=0
LIST=0
fail() { echo "ERROR: $*" >&2; exit 1; }
usage() {
  cat <<'EOF'
Usage: bash scripts/install.sh [options]
  --team ID          Apple development team ID (or CARCANVAS_TEAM_ID)
  --app-group ID     Registered App Group (or CARCANVAS_APP_GROUP)
  --bundle-id ID     Registered bundle ID (default: com.cpatain.carcanvas)
                     or CARCANVAS_BUNDLE_ID
  --device UDID      Select a physical iPhone/iPad; auto-select if only one
  --list             List eligible physical devices and exit
  --release          Build Release instead of Debug
  --launch           Launch the installed app
  -h, --help         Show help

Requires Xcode 26+, XcodeGen, a trusted device with Developer Mode enabled,
and an Xcode account/team that can sign the selected App Group.
EOF
}
while [ "$#" -gt 0 ]; do
  case "$1" in
    --team|--app-group|--bundle-id|--device)
      [ "$#" -ge 2 ] && [[ "$2" != --* ]] && [ -n "$2" ] || fail "Missing value for $1"
      case "$1" in
        --team) TEAM="$2" ;;
        --app-group) GROUP="$2" ;;
        --bundle-id) BUNDLE="$2" ;;
        --device) DEVICE="$2" ;;
      esac
      shift 2 ;;
    --release) CONFIG=Release; shift ;;
    --launch) LAUNCH=1; shift ;;
    --list) LIST=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) fail "Unknown option: $1 (see --help)" ;;
  esac
done
[[ "$(uname -s)" == Darwin ]] || fail "Run on macOS with Xcode installed."
command -v xcodegen >/dev/null || fail "Install XcodeGen: brew install xcodegen"
xcodebuild -version || fail "Select a full Xcode installation with xcode-select."
xcrun --find devicectl >/dev/null || fail "Xcode devicectl is unavailable."
if [ "$LIST" -eq 0 ]; then
  [[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || fail "Provide your 10-character Team ID via --team or CARCANVAS_TEAM_ID."
  [[ "$GROUP" =~ ^group\.[A-Za-z0-9.-]+$ ]] && [ "$GROUP" != group.example.carcanvas.wq ] || fail "Provide your registered App Group via --app-group or CARCANVAS_APP_GROUP."
  [[ "$BUNDLE" =~ ^[A-Za-z0-9.-]+$ ]] || fail "Invalid bundle ID."
fi
echo "==> Generate Xcode project"
xcodegen generate --spec project.yml
echo "==> Find physical iOS devices"
DESTINATIONS="$(xcodebuild -project CarCanvas.xcodeproj -scheme CarCanvas -showdestinations)"
DEVICES="$(printf '%s\n' "$DESTINATIONS" | awk '
  /Ineligible destinations/ { exit }
  /platform:iOS,/ && !/placeholder/ {
    if (match($0, /id:[[:space:]]*[^,}]+/)) {
      id=substr($0,RSTART,RLENGTH); sub(/^id:[[:space:]]*/, "", id)
      sub(/[[:space:]]+$/, "", id); print id
    }
  }' | sort -u)"
if [ "$LIST" -eq 1 ]; then printf "%s\n" "$DESTINATIONS"; exit 0; fi
if [ -z "$DEVICES" ]; then
  fail "No eligible physical iOS devices. Connect/unlock your device, trust this Mac, and enable Developer Mode."
fi
if [ -z "$DEVICE" ]; then
  if [ "$(printf "%s\n" "$DEVICES" | wc -l | tr -d " ")" -ne 1 ]; then
    printf "%s\n" "$DESTINATIONS"
    fail "Multiple devices found; use --device UDID."
  fi
  DEVICE="$DEVICES"
fi
printf "%s\n" "$DEVICES" | grep -Fxq -- "$DEVICE" || fail "Device not eligible: $DEVICE (see --list)."

DERIVED="$ROOT/.build/device"
mkdir -p "$DERIVED"
ENTITLEMENTS="$(mktemp "$DERIVED/entitlements.XXXXXXXX")"
trap 'rm -f "$ENTITLEMENTS"' EXIT
cp "$ROOT/CarCanvas/CarCanvas.entitlements" "$ENTITLEMENTS"
/usr/libexec/PlistBuddy -c "Set :com.apple.security.application-groups:0 $GROUP" "$ENTITLEMENTS"
echo "==> Build and sign ($CONFIG) for $DEVICE"
if ! xcodebuild \
  -project CarCanvas.xcodeproj -scheme CarCanvas \
  -configuration "$CONFIG" -destination "platform=iOS,id=$DEVICE" \
  -derivedDataPath "$DERIVED" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  "DEVELOPMENT_TEAM=$TEAM" "PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE" \
  "CODE_SIGN_ENTITLEMENTS=$ENTITLEMENTS" CODE_SIGN_STYLE=Automatic \
  CARCANVAS_DEVICE_INSTALL=YES ENABLE_USER_SCRIPT_SANDBOXING=NO build; then
  fail "Build/sign failed. Check Xcode Accounts, team, bundle ID and App Group provisioning. The App Group capability must be supported by your team."
fi
APP="$DERIVED/Build/Products/$CONFIG-iphoneos/CarCanvas.app"
[ -d "$APP" ] || fail "App not found: $APP"
codesign --verify --strict "$APP"
for lang in en ja zh-Hans; do
  for name in Localizable.strings InfoPlist.strings; do
    [ -s "$APP/$lang.lproj/$name" ] || fail "Missing signed localization: $lang/$name"
  done
done
echo "==> Install on device"
xcrun devicectl device install app --device "$DEVICE" "$APP"
echo "Installed: $BUNDLE"
if [ "$LAUNCH" -eq 1 ]; then
  xcrun devicectl device process launch --device "$DEVICE" "$BUNDLE"
fi
