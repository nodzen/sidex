#!/bin/bash
# Offline regression checks. No device, keychain, signing or network access.
set -e
cd "$(dirname "$0")/.."
source ./sidex
ensure_helper
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export TMPDIR="$T/tmp" SIDEX_DEVICES_JSON="$T/devices" SIDEX_APPS_JSON="$T/apps"
mkdir "$TMPDIR"
cat > "$SIDEX_DEVICES_JSON" <<'JSON'
{"result":{"devices":[
  {"udid":"00000000-0000000000000000","properties":{"connection":{"state":"unavailable"}}},
  {"udid":"11111111-1111111111111111","deviceProperties":{"name":"One"}},
  {"udid":"22222222-2222222222222222","deviceProperties":{"name":"Two"}}]}}
JSON
printf '2\n1\nmissing.ipa\nd\n1\nq\n' | /bin/bash sidex > "$T/menu" 2>&1
grep -q 'No such file: missing.ipa' "$T/menu"
[ "$(grep -c 'sidex — Two' "$T/menu")" = 2 ]
grep -q 'sidex — One' "$T/menu"
[ -z "$(ls -A "$TMPDIR")" ]

TEAM=AAAAAAAAAA; APP_BID=com.kdt.livecontainer; UDID=test
VERSION=3.8.16; BUILD=123; CACHE=$T; CHANNEL=nightly; ASSET=LiveContainer.ipa; DIGEST=first
cat > "$SIDEX_APPS_JSON" <<'JSON'
{"result":{"apps":[
  {"bundleIdentifier":"com.kdt.livecontainer.AAAAAAAAAA.widget"},
  {"bundleIdentifier":"com.kdt.livecontainer.BBBBBBBBBB"},
  {"bundleIdentifier":"com.kdt.livecontainerT3A.AAAAAAAAAA","version":"3.8.9","bundleVersion":"100"},
  {"bundleIdentifier":"com.kdt.livecontainer.AAAAAAAAAA","version":"3.8.15","bundleVersion":"122","url":"old"}]}}
JSON
device_apps
choose_target <<< 2
[ "$APP_NEW" = "$APP_BID"T3A."$TEAM" ]
choose_target <<< 1
[ "$APP_NEW" = "$APP_BID.$TEAM" ]
sleep() { :; }
if (verify_install) 2> "$T/error"; then exit 1; fi
grep -q 'Could not verify' "$T/error"
sed 's/3.8.15/3.8.16/;s/122/123/;s/old/new/' <<< "$APPS_JSON" > "$SIDEX_APPS_JSON"
verify_install
choose_target <<< 1 > "$T/status"
grep -q 'Already on the latest' "$T/status"
DIGEST=second
choose_target <<< 1 > "$T/status"
grep -q 'revision may differ' "$T/status"
is_downgrade 3.8.16 3.8.9

# Identical tag and version, different nightly assets. Never replace the cache with a bad download.
curl() {
  if [[ "$*" == *api.github.com* ]]; then
    echo "{\"tag_name\":\"nightly\",\"assets\":[{\"name\":\"$ASSET\",\"browser_download_url\":\"https://github.com/LiveContainer/LiveContainer/releases/download/nightly/$ASSET\",\"digest\":\"sha256:$expected\"}]}"
  else
    printf '%s' "$content" > "$IPA"
  fi
}
WORK=$(mktemp -d "$T/job.XXXXXX"); content=original
expected=$(printf '%s' "$content" | shasum -a 256 | cut -d' ' -f1)
fetch_livecontainer
WORK=$(mktemp -d "$T/job.XXXXXX"); content=corrupt
fetch_livecontainer
[ "$(cat "$IPA")" = original ]
WORK=$(mktemp -d "$T/job.XXXXXX"); expected=$(printf 'changed' | shasum -a 256 | cut -d' ' -f1)
if (fetch_livecontainer) 2> "$T/error"; then exit 1; fi
grep -q 'SHA-256 mismatch' "$T/error"
[ "$(cat "$CACHE/$CHANNEL-$ASSET")" = original ]
# Never extend an unconfirmed same-version install. Track the shortest profile.
verify_install
[ "$REPLACEMENT_CONFIRMED" = 0 ]
EXPIRY_DIR="$T/profiles"; DEVICE_NAME='Test (iOS 18, USB)'; APP_DIR="$T/Example.app"
PROFILE_EXPIRY=""; now=$(date +%s); SIDEX_REMINDERS=1
security() {
  printf '<plist version="1.0"><dict><key>ProvisionedDevices</key><array><string>test</string></array><key>ExpirationDate</key><date>%s</date></dict></plist>\n' "$(date -u -r "$4" '+%Y-%m-%dT%H:%M:%SZ')"
}
osascript() { printf '%s\n' "$5" > "$T/reminder-$2"; }
check_profile "$((now + 604800))" app
check_profile "$((now + 300000))" extension
[ "$PROFILE_EXPIRY" = "$((now + 300000))" ]
record_expiry
[ "$(cat "$T"/reminder-*)" = "$((PROFILE_EXPIRY - 86400))" ]
record_expiry 2> "$T/warning"
grep -q 'did NOT change' "$T/warning"
PROFILE_EXPIRY=$((now + 604800))
record_expiry > "$T/update"
grep -q 'Profile renewed' "$T/update"
[ "$(cat "$T"/reminder-*)" = "$((PROFILE_EXPIRY - 86400))" ]
cmd_status > "$T/status"
[ "$(wc -l < "$T/status")" -eq 1 ]
grep -q 'Test — Example' "$T/status"
echo 'OK'
