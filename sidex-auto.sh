# Sourced by sidex. One explicitly selected installation and one pinned IPA per Mac user.
AUTO_ACTION=manual
AUTO_DIR="$HOME/Library/Application Support/sidex/auto"
AUTO_LABEL=io.github.nodzen.sidex.refresh
AUTO_AGENT="$HOME/Library/LaunchAgents/$AUTO_LABEL.plist"

install_lock() {
  mkdir -p "$AUTO_DIR" || fail "Cannot create sidex settings directory"
  exec 9>"$AUTO_DIR/install.lock" || fail "Cannot open installation lock"
  /usr/bin/lockf -st 0 9 || fail "Another sidex install is in progress"
}

# macOS can redact the SSID. Pin the router of the active Wi-Fi interface instead.
home_network() {
  local global dev service router
  global="$(echo 'show State:/Network/Global/IPv4' | /usr/sbin/scutil)" || return 1
  dev="$(awk '/PrimaryInterface :/{print $3}' <<< "$global")"
  service="$(awk '/PrimaryService :/{print $3}' <<< "$global")"
  [ -n "$dev" ] && [ -n "$service" ] || return 1
  /usr/sbin/ipconfig getsummary "$dev" | grep -q 'InterfaceType : WiFi' || return 1
  router="$(echo "show State:/Network/Service/$service/IPv4" | /usr/sbin/scutil | awk '/ARPResolvedHardwareAddress :/{print $3}')"
  [[ "$router" =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]] && [ "$router" != 00:00:00:00:00:00 ] || return 1
  printf '%s' "$router" | shasum -a 256 | cut -d' ' -f1
}

auto_settings() {
  [ -f "$AUTO_DIR/settings" ] || return 1
  IFS='|' read -r AUTO_UDID AUTO_TEAM AUTO_BUNDLE AUTO_HOME AUTO_SHA AUTO_LOCATION AUTO_STRIP < "$AUTO_DIR/settings" || return 1
  [ -n "$AUTO_UDID" ] && [ -n "$AUTO_TEAM" ] && [ -n "$AUTO_BUNDLE" ] && [ -n "$AUTO_HOME" ] &&
    [ -n "$AUTO_SHA" ] && [ -n "$AUTO_LOCATION" ]
}

location_hash() { printf '%s' "$1" | shasum -a 256 | cut -d' ' -f1; }

auto_save() { # Run under install_lock. A partial write leaves a hash mismatch, never a new target.
  local sha
  [ -n "$1" ] || return 1
  if [ "$IPA" != "$AUTO_DIR/source.ipa" ]; then
    cp "$IPA" "$AUTO_DIR/source.tmp" && chmod 600 "$AUTO_DIR/source.tmp" &&
      mv -f "$AUTO_DIR/source.tmp" "$AUTO_DIR/source.ipa" || return 1
  fi
  sha="$(shasum -a 256 "$AUTO_DIR/source.ipa" | cut -d' ' -f1)"
  [ -n "$sha" ] || return 1
  printf '%s|%s|%s|%s|%s|%s|%s\n' "$UDID" "$TEAM" "$APP_NEW" "$AUTO_HOME" "$sha" "$(location_hash "$1")" "$STRIP_WATCH" > "$AUTO_DIR/settings.tmp" &&
    mv -f "$AUTO_DIR/settings.tmp" "$AUTO_DIR/settings"
}

auto_agent_plist() {
  local f="$1" arg
  plutil -create xml1 "$f" && plutil -insert Label -string "$AUTO_LABEL" "$f" &&
    plutil -insert StartInterval -integer 900 "$f" && plutil -insert ProgramArguments -array "$f" || return 1
  for arg in /bin/bash "$SCRIPT_DIR/sidex" auto run; do
    plutil -insert ProgramArguments -string "$arg" -append "$f" || return 1
  done
  plutil -lint -s "$f"
}

auto_setup() {
  local domain="gui/$(id -u)" file
  [ -n "$INSTALLED" ] && [ -n "$OLD_URL" ] && [ -n "$VERSION" ] && [ -n "$BUILD" ] &&
    [ "$OLD_VERSION" = "$VERSION" ] && [ "$OLD_BUILD" = "$BUILD" ] || fail "Choose the IPA and copy already installed on this phone."
  file="$(expiry_file "$UDID" "$APP_NEW")"
  [ -s "$file" ] || fail "No saved expiry for this copy. Install it once with sidex first."
  AUTO_HOME="$(home_network)" || fail "Connect this Mac to your home Wi-Fi first."
  info "Re-sign $APP_NEW ($VERSION) on ${DEVICE_NAME%% (iOS *} when less than 48h remain."
  info "This replaces any previous auto-refresh target and saves one local IPA."
  confirm "Use the current Wi-Fi as home and enable automatic refresh?" || return 0
  mkdir -p "${AUTO_AGENT%/*}" || fail "Cannot create LaunchAgents directory"
  auto_agent_plist "$WORK/agent.plist" || fail "Cannot create launch agent"
  auto_save "$OLD_URL" || fail "Cannot save auto-refresh IPA"
  launchctl bootout "$domain/$AUTO_LABEL" >/dev/null 2>&1 || :
  mv -f "$WORK/agent.plist" "$AUTO_AGENT" && launchctl bootstrap "$domain" "$AUTO_AGENT" || fail "Cannot start refresh agent. Run sidex auto disable, then retry."
  info "Auto-refresh enabled. Check with: sidex auto status"
}

auto_connected() {
  [ "$(home_network)" = "$AUTO_HOME" ] || return 1
  local row
  row="$(devices_json | "$HELPER" devices wifi | awk -F'|' -v id="$AUTO_UDID" '$1==id {print;exit}')"
  [ -n "$row" ] || return 1
  DEVICE_NAME="${row#*|}"
}

auto_due() {
  local file expiry
  file="$(expiry_file "$AUTO_UDID" "$AUTO_BUNDLE")"
  [ -f "$file" ] && IFS= read -r expiry < "$file" || return 1
  [[ "$expiry" =~ ^[0-9]+$ ]] && [ "$expiry" -le "$(($(date +%s) + 48*3600))" ]
}

auto_target() {
  local row
  row="$(awk -F'|' -v id="$AUTO_BUNDLE" '$1==id' <<< "$1")"
  IFS='|' read -r INSTALLED OLD_VERSION OLD_BUILD OLD_URL <<< "$row"
  [ "$INSTALLED" = "$AUTO_BUNDLE" ] && [ -n "$OLD_URL" ] && [ "$(location_hash "$OLD_URL")" = "$AUTO_LOCATION" ] &&
    [ "$VERSION" = "$OLD_VERSION" ] && [ "$BUILD" = "$OLD_BUILD" ] || fail "Installed copy changed. Reconfigure auto-refresh."
  APP_NEW="$INSTALLED"
}

auto_run() {
  auto_settings && auto_due || return 0
  install_lock
  auto_settings && auto_due || return 0
  ensure_helper
  auto_connected || return 0
  exec > "$AUTO_DIR/last.log" 2>&1
  date
  UDID="$AUTO_UDID"; SIDEX_TEAM="$AUTO_TEAM"; AUTO_ACTION=run
  [ "$(shasum -a 256 "$AUTO_DIR/source.ipa" | cut -d' ' -f1)" = "$AUTO_SHA" ] || fail "Auto-refresh IPA missing or changed"
  cmd_install "$AUTO_DIR/source.ipa" </dev/null
}

cmd_auto() (
  umask 077
  local action="${1:-}" domain="gui/$(id -u)"
  if [ -z "$action" ]; then
    menu 'Home Wi-Fi auto-refresh' s 's|Status' 'e|Enable / change IPA (use your installed version)' 'd|Disable' 'q|Back'
    case "$REPLY" in s) action=status ;; e) action=enable ;; d) action=disable ;; *) exit 0 ;; esac
  else shift; fi
  case "$action" in
    enable) AUTO_ACTION=setup; cmd_install "$@" ;;
    run) auto_run ;;
    status)
      auto_settings || { info 'Auto-refresh disabled'; exit 0; }
      info "Auto-refresh: $AUTO_BUNDLE"
      launchctl print "$domain/$AUTO_LABEL" >/dev/null 2>&1 || info 'Agent not running. Re-enable auto-refresh.'
      ensure_helper
      if auto_connected; then info "Home Wi-Fi: $DEVICE_NAME"; else info 'Waiting for home Wi-Fi and paired phone over Wi-Fi'; fi
      if auto_due; then info 'Refresh due (checks every 15 minutes)'; else info 'Not due yet or no saved expiry'; fi
      if [ -s "$AUTO_DIR/last.log" ]; then tail -3 "$AUTO_DIR/last.log"; fi ;;
    disable)
      install_lock
      launchctl bootout "$domain/$AUTO_LABEL" >/dev/null 2>&1 || :
      rm -f "$AUTO_AGENT" "$AUTO_DIR"/{source.ipa,source.tmp,settings,settings.tmp,last.log}
      info 'Auto-refresh disabled. Saved expiry and reminder kept.' ;;
    *) fail 'Usage: sidex auto [enable [IPA] | status | disable]' ;;
  esac
)
