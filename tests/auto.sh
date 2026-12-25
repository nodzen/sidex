#!/bin/bash
# Test the complete scheduled path without touching launchd, Xcode signing or a real phone.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T" TMPDIR="$T" SIDEX_REMINDERS=0
source ./sidex
ensure_helper
real_helper=$HELPER
HELPER="$T/helper"
printf '#!/bin/bash\n[ "$1" = entitlements ] && exit 0\nexec "%s" "$@"\n' "$real_helper" > "$HELPER"
chmod +x "$HELPER"
TEAM=AAAAAAAAAA; UDID=11111111-1111111111111111; DEVICE_NAME='Test (iOS 27, USB)'
APP_NEW=com.kdt.livecontainerT3A.$TEAM
SIDEX_TEAM=$TEAM; SIDEX_APPS_JSON="$T/apps"; SIDEX_DEVICES_JSON="$T/devices"
mkdir -p "$T/Payload/Example.app" "$EXPIRY_DIR"
cat > "$T/Payload/Example.app/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.kdt.livecontainer</string>
<key>CFBundleShortVersionString</key><string>1.2</string><key>CFBundleVersion</key><string>12</string>
</dict></plist>
PLIST
(cd "$T" && zip -qr example.ipa Payload)
apps() {
  cat > "$SIDEX_APPS_JSON" <<JSON
{"result":{"apps":[{"bundleIdentifier":"com.kdt.livecontainer.$TEAM","version":"1.2","bundleVersion":"12","url":"wrong"},
{"bundleIdentifier":"$APP_NEW","version":"$1","bundleVersion":"12","url":"$2"}]}}
JSON
}
devices() {
  cat > "$SIDEX_DEVICES_JSON" <<JSON
{"result":{"devices":[{"udid":"$UDID","properties":{"connection":{"transportType":"$1","pairingState":"$2"}}}]}}
JSON
}
network=home
home_network() { echo "$network"; }
confirm() { return 0; }
launchctl() { return 0; }
xcodebuild() { echo 'Xcode 27'; }
mint() { touch "$2"; PROFILE_EXPIRY=$(($(date +%s)+604800)); }
profile_cert() { echo fake; }
codesign() { return 0; }
export_p12() { touch "$T/attempted-export"; exit 1; }
xcrun() {
  [ "$1 $2 $3 $4" = 'devicectl device install app' ] && [ "$6" = "$UDID" ] || exit 1
  plutil -extract CFBundleIdentifier raw "$7/Info.plist" > "$T/installed"
  apps 1.2 renewed
}
apps 1.2 old
devices wired paired
file=$(expiry_file "$UDID" "$APP_NEW")
printf '%s\nTest\n' "$(($(date +%s)+604800))" > "$file"
cmd_auto enable "$T/example.ipa" <<< 2
[ -e "$AUTO_DIR/source.ipa" ] && [ -e "$AUTO_AGENT" ] || exit 1
[ "$(plutil -extract StartInterval raw "$AUTO_AGENT")" = 900 ]
rm "$T/example.ipa"
cmd_auto run
[ ! -e "$AUTO_DIR/last.log" ]
printf '%s\nTest\n' "$(($(date +%s)+86400))" > "$file"
cmd_auto run # wired
[ ! -e "$T/installed" ]
devices localNetwork unpaired
cmd_auto run
[ ! -e "$T/installed" ]
devices localNetwork paired
network=away; cmd_auto run
[ ! -e "$T/installed" ]
network=home
apps 1.3 old
if cmd_auto run; then exit 1; fi
grep -q 'Installed copy changed' "$AUTO_DIR/last.log"
apps 1.2 replaced
if cmd_auto run; then exit 1; fi
[ ! -e "$T/installed" ]
apps 1.2 old
cmd_auto run || { cat "$AUTO_DIR/last.log"; exit 1; }
[ "$(cat "$T/installed")" = "$APP_NEW" ]
[ ! -e "$T/attempted-export" ]
auto_settings
[ "$AUTO_LOCATION" = "$(location_hash renewed)" ]
if auto_due; then exit 1; fi
cmd_auto disable
[ ! -e "$AUTO_AGENT" ] && [ ! -e "$AUTO_DIR/source.ipa" ] && [ -e "$file" ] || exit 1
echo 'Auto OK'
