# VLESSApp (macOS MVP)

A native macOS SwiftUI MVP client for importing VLESS links, saving profiles, generating Xray JSON config, and running Xray as a local subprocess.

## What this MVP does

- Native macOS app window (SwiftUI)
- Import VLESS URL from a text field
- Parse URL into structured profile model
- Save/load profiles between launches
- Show saved profiles list
- Connect/disconnect controls
- Connection status in UI + menu bar quick actions
- Live Xray stdout/stderr logs in UI
- Generate an Xray config JSON from selected profile
- Launch and stop Xray process cleanly
- Automatically enables macOS system proxy on connect (and restores previous proxy settings on disconnect)

## What this MVP does not do (by design)

- No Apple Network Extension integration yet
- No full system VPN tunnel integration yet
- No iOS app
- No updater/auth/subscription/analytics/backend

## Requirements

- macOS 13+
- Xcode 15+
- Xray core binary for macOS (`xray`)

## Open/build in Xcode

1. Open `/Users/egormasasin/Desktop/VLESSAPP/Package.swift` in Xcode.
2. Select the `VLESSApp` executable scheme.
3. Build and run.

## Build release artifacts

To create release artifacts locally:

```bash
cd /Users/egormasasin/Desktop/VLESSAPP
chmod +x scripts/package_release.sh scripts/verify_release_bundle.sh
./scripts/package_release.sh
./scripts/verify_release_bundle.sh
```

Output files:

- `/Users/egormasasin/Desktop/VLESSAPP/dist/VLESSApp.zip`
- `/Users/egormasasin/Desktop/VLESSAPP/dist/VLESSApp.dmg`

If `xray` exists in one of these locations, it will be bundled into the app automatically:

1. `XRAY_EXECUTABLE=/absolute/path/to/xray`
2. `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Resources/xray/xray`
3. `~/Library/Application Support/VLESSApp/bin/xray`

Current packaging uses ad-hoc signing by default for local distribution. For public release, use Developer ID signing plus notarization.

## Signed and notarized release

1. Find your signing identities:

```bash
security find-identity -v -p codesigning
```

2. Build signed artifacts:

```bash
cd /Users/egormasasin/Desktop/VLESSAPP
APP_SIGN_IDENTITY="Developer ID Application: YOUR NAME (TEAMID)" \
INSTALLER_SIGN_IDENTITY="Developer ID Installer: YOUR NAME (TEAMID)" \
DMG_SIGN_IDENTITY="Developer ID Application: YOUR NAME (TEAMID)" \
./scripts/package_release.sh
```

3. Store notarization credentials in Keychain once:

```bash
xcrun notarytool store-credentials TUANETBOX_NOTARY \
  --apple-id "you@example.com" \
  --team-id "TEAMID" \
  --password "app-specific-password"
```

4. Notarize the installer package:

```bash
NOTARY_KEYCHAIN_PROFILE="TUANETBOX_NOTARY" \
./scripts/notarize_release.sh /Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.pkg
```

You can notarize the DMG too by passing `/Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.dmg` instead of the PKG.

## Where to place Xray binary

Supported paths (first found is used):

1. `XRAY_EXECUTABLE` env var pointing to full path
2. Bundled resource path in this project:
   - `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Resources/xray/xray`
3. User Application Support path:
   - `~/Library/Application Support/VLESSApp/bin/xray`

Make sure it is executable:

```bash
chmod +x /path/to/xray
```

## VLESS import behavior

Input format example:

```text
vless://UUID@server.example.com:443?encryption=none&security=tls&type=ws&host=cdn.example.com&path=%2Fws&sni=server.example.com#MyProfile
```

Parsed fields (MVP):

- `id` (UUID)
- `host/address`
- `port`
- `security`
- `type` (transport)
- `sni`
- `flow`
- `path`
- `host`
- `serviceName`
- profile name from URL fragment (`#name`)

Unsupported/extra parameters are preserved as metadata and logged as warnings.

## Generated local proxy ports

When connected, Xray runs with local inbounds:

- SOCKS5: `127.0.0.1:10808`
- HTTP: `127.0.0.1:10809`

You can point apps/tools at those local proxy ports.

## System-wide routing behavior in this version

- By default, the app enables system SOCKS/HTTP/HTTPS proxy for the active macOS network service on `Connect`.
- On `Disconnect` (or Xray failure), the app restores previous proxy settings captured before connect.
- This makes it behave as a real desktop proxy client for system traffic.
- It still does **not** show as a native macOS VPN tunnel because this MVP does not use Network Extension yet.

## Architecture

Source tree:

- `Sources/VLESSApp/VLESSApp.swift` app entry + menu bar extra
- `Sources/VLESSApp/Views/` SwiftUI views
- `Sources/VLESSApp/ViewModels/AppViewModel.swift` state/actions (MVVM)
- `Sources/VLESSApp/Models/` profile/state models
- `Sources/VLESSApp/Services/`
  - `ProfileStoreService.swift` local JSON persistence
  - `XrayClientService.swift` parse + config generation + process launch/stop + logs
  - `SystemProxyService.swift` active network service detection + system proxy on/off + restore
- `Sources/VLESSApp/Utilities/` helpers

## MVP TODO points for future full VPN integration

Search for `TODO` in:

- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Services/XrayClientService.swift`

Those marks indicate where Network Extension based tunnel lifecycle should replace subprocess-only MVP behavior.

## Limitations

- Not all VLESS transport/security permutations are fully mapped
- `kcp`, `quic`, `http` are partial support in this MVP generator
- No Apple Network Extension packet tunnel (so no native VPN status icon/tunnel interface)
- Process lifecycle is app-local only
