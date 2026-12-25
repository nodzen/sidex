#!/bin/bash
# Exercise cache isolation and renewal without touching the user's Xcode directory.
set -e
cd "$(dirname "$0")/.."
source ./sidex
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
HOME="$T/home"; TEAM=AAAAAAAAAA; UDID=phone; bundle=com.example.test
modern="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
legacy="$HOME/Library/MobileDevice/Provisioning Profiles"
mkdir -p "$modern" "$legacy"
security() { cat "$4"; }
MINT_STARTED=$(date +%s)
fixture() { # uuid, bundle, age in seconds, optional device and managed flag
  local start=$((MINT_STARTED - $3))
  cat <<PLIST
<plist version="1.0"><dict>
<key>UUID</key><string>$1</string>
<key>Entitlements</key><dict><key>application-identifier</key><string>$TEAM.$2</string></dict>
<key>TeamIdentifier</key><array><string>$TEAM</string></array>
<key>IsXcodeManaged</key><${5:-true}/><key>LocalProvision</key><true/>
<key>ProvisionedDevices</key><array><string>${4:-phone}</string></array>
<key>CreationDate</key><date>$(date -ur "$start" '+%Y-%m-%dT%H:%M:%SZ')</date>
<key>ExpirationDate</key><date>$(date -ur "$((start + 604800))" '+%Y-%m-%dT%H:%M:%SZ')</date>
</dict></plist>
PLIST
}
fixture old "$bundle" 3600 > "$modern/app.mobileprovision"
fixture oldExt "$bundle.share" 3600 > "$legacy/share.mobileprovision"
fixture manual "$bundle" 3600 phone false > "$modern/manual.mobileprovision"
fixture other "$bundle" 3600 another > "$modern/other.mobileprovision"
fixture unrelated "$bundle.widget" 3600 > "$modern/widget.mobileprovision"
HELD_COUNT=0; HOLD_ID=test; OLD_UUIDS=''; PROFILE_EXPIRY=''
(
  trap 'restore_profiles' EXIT
  hold_profiles "$TEAM.$bundle" "$TEAM.$bundle.share"
  [ "$HELD_COUNT" = 2 ] && [ ! -e "$modern/app.mobileprovision" ] && [ ! -e "$legacy/share.mobileprovision" ] || exit 2
  [ -f "$modern/manual.mobileprovision" ] && [ -f "$modern/other.mobileprovision" ] && [ -f "$modern/widget.mobileprovision" ] || exit 2
  echo 'isolated' > "$T/checked"
  fail 'simulated Xcode error'
) 2> "$T/error" && exit 1
[ -f "$T/checked" ] && [ -f "$modern/app.mobileprovision" ] && [ -f "$legacy/share.mobileprovision" ] || exit 1
hold_profiles "$TEAM.$bundle" "$TEAM.$bundle.share"
restore_profiles
[ "$HELD_COUNT" = 0 ]
fixture old "$bundle" 0 > "$T/profile"
if (check_profile "$T/profile" "$bundle") 2> "$T/error"; then exit 1; fi
grep -q 'fresh seven-day profile' "$T/error"
fixture different "$bundle" 3600 > "$T/profile"
if (check_profile "$T/profile" "$bundle") 2> "$T/error"; then exit 1; fi
grep -q 'fresh seven-day profile' "$T/error"
fixture fresh "$bundle" 0 > "$T/profile"
check_profile "$T/profile" "$bundle"
[ "$PROFILE_EXPIRY" = "$((MINT_STARTED + 604800))" ]
echo 'Profiles OK'
