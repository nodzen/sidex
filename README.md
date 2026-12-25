# sidex

Install any `.ipa` on your iPhone with a free Apple ID. Uses Xcode's own login — no servers, no Anisette.

## Requirements

- macOS + full Xcode 15+ with your Apple ID (Xcode → Settings → Accounts)
- iPhone on USB or Wi-Fi, unlocked, Developer Mode on
- Nothing else: helper compiles once with `swiftc` and is cached in `helper-cache/`

## Install

```bash
git clone https://github.com/nodzen/sidex.git
cd sidex
/bin/bash sidex /path/to/app.ipa
```

No path → select an iPhone (automatic if only one is available), then install, export a certificate or pair. Use ↑/↓ and Enter to choose, `d` + Enter to change devices and `q` or Esc to go back. Number keys and piped input also work. Errors return to the menu. Drag & drop a local `.ipa` at the install prompt.

## How it works

1. Find iPhone + Team ID.
2. Read the IPA and match the installed app by bundle ID and signing team. Pick the copy to update if prompted. No uninstall.
3. Build a stub project so Xcode mints profiles (also registers the device).
4. Re-sign everything with your team, entitlements from profiles.
5. Install the signed `.app` via `devicectl`, re-read the installed version and build, launch, print profile expiry.

Temporary build products, DerivedData and the auto-import certificate are removed after each attempt. Explicit `cert` and `pair` exports are kept.

~5 min. Re-run to refresh. Missing pairing fixed mid-install.

## Commands

- `sidex <app.ipa> [--keep-watch]` — install/refresh
- `sidex install` — choose a local IPA or an official LiveContainer download
- `sidex install stable` / `sidex install nightly` — latest LiveContainer, add `--sidestore` for the combined IPA
- `sidex pair [--to NAME|BUNDLE] [--out FILE] [--save-only]` — pairing file
- `sidex cert [--password PW] [--out FILE] [--push-to NAME|BUNDLE] [--import-to NAME|BUNDLE]` — dev identity `.p12`
- `sidex devices` / `sidex apps` — list
- `sidex auto` — set up, inspect or disable home Wi-Fi refresh
- `sidex status` — saved expiry dates, no phone needed; `sidex status --remind` syncs once without changing your preference
- `sidex reminders on|off|status` — manage automatic macOS reminders (off by default)
- `sidex unpair` — forget this Mac
- `SIDEX_TEAM=XXXXXXXXXX sidex …` — skip Team ID detection

## LiveContainer

Downloads check [GitHub releases](https://github.com/LiveContainer/LiveContainer/releases) each time (`latest` for stable, `nightly` tag for nightly). sidex verifies SHA-256 and caches at most one IPA per channel and variant in `~/Library/Caches/sidex/`. Local IPA installs do not check GitHub.

A downgrade needs confirmation. Nightlies can share version numbers, so sidex also records the downloaded digest and installed app path after verification. If the latest build is already installed, you can still refresh its signature. Both variants use the same bundle ID: choose the intended copy before updating.

sidex hands the signing certificate to LiveContainer through its URL scheme — no password typing, no file picking (`sidex cert --import-to LiveContainer` refreshes the certificate alone).

**App Group / share sheet:** not available through Xcode yet. `xcodebuild` can enable the App Groups capability on an App ID but cannot create or link the group itself (`canRequestFromPortal: false`), so LiveContainer still reports `App Group ID: unknown` and its share sheet stays empty. This is under investigation. Installing and certificate import work as usual.

## Signature expiry

Seven days start when **Apple issues the profile**, not when you install an update. To request fresh free profiles, sidex temporarily sets aside matching Xcode-managed cache entries for the selected team, device, app and extensions. It restores them after provisioning or on failure. Apple controls issuance: if Xcode returns a cached UUID or an old seven-day profile, sidex stops before installation.

After a verified install sidex saves the earliest actual expiry across the app and its extensions in `~/Library/Application Support/sidex/profiles/`. It warns when the date did not move forward. If replacement cannot be confirmed, it keeps the previous record.

**macOS Reminders are off by default.** Use `./sidex reminders on` or menu **6 → Enable** to sync existing expiry dates and future installs, including auto-refresh. `./sidex reminders off` stops automatic sync without deleting existing tasks. Local expiry tracking works either way.

When enabled, one task per phone and bundle ID in macOS Reminders (`Device — App — Expiry`) is scheduled 24 hours before expiry (or shortly if less time remains). Allow Automation access to Reminders and enable notifications. `SIDEX_REMINDERS=1` or `0` overrides automatic sync for a single invocation. `sidex status` reports the last saved dates, not live device data.

## Home Wi-Fi auto-refresh (opt-in)

1. While at home, connect the Mac to Wi-Fi. Pair the iPhone in Xcode and enable **Connect via network** if offered. Unplug USB and check `./sidex devices` shows Wi-Fi.
2. Choose **5 → Enable** in the main menu, or run `./sidex auto enable /path/to/app.ipa`. Give it the **same IPA** as the current installation, select the right copy and confirm the network. Setup can use USB and does not reinstall the app. A previous verified sidex install with a saved expiry is required.
3. Check `./sidex auto status`. Use `./sidex auto disable` to remove the user LaunchAgent and cached IPA. Disabling does not remove the iPhone app, expiry record or reminder.

One target per Mac user. Every 15 minutes in the final 48 hours, the agent checks the Wi-Fi router fingerprint and looks for the exact paired iPhone over Wi-Fi. It re-signs the saved IPA, **not** the newest GitHub release. A confirmed manual update through sidex on this device and bundle replaces the saved copy. If a different installation or version is detected, re-enable with the matching IPA. The agent never initiates pairing, exports a certificate or launches the app.

Keep this checkout at the same path, with the Mac awake, signed in, Xcode authenticated, and the iPhone reachable. iOS may require an unlock. Apple and Xcode may require interaction; if needed, refresh manually. The agent uses the saved expiry and reminder logic above. If the router changes, reconfigure at home. Settings, one IPA and the latest attempt log are under `~/Library/Application Support/sidex/auto/`.

## Limits (free Apple ID)

- Free profiles last up to 7 days — refresh before expiry.
- ~3 apps installed at once, ~10 App IDs per team.
- No push; other capabilities only if already on those App IDs.

Run `/bin/bash sidex` with no args for the interactive menu.
