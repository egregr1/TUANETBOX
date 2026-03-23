# TUANETBOX

TUANETBOX is a native macOS SwiftUI desktop client foundation for VLESS/Xray. It imports VLESS links, stores profiles locally, generates Xray configuration, launches Xray as a managed subprocess, and can route traffic through local proxy mode with optional macOS system proxy integration.

This repository is intended to be a reliable proxy-based macOS product foundation first. It is not yet a full Network Extension VPN product.

## Product Scope

Current capabilities:

- import one or many VLESS links at once
- create / edit / delete profiles
- export a selected profile as link text
- backup / restore profiles as JSON
- persist profiles, selected profile, proxy mode, and last-used profile
- generate stable Xray JSON
- validate generated config with `xray run -test` before launch
- start / stop Xray safely
- avoid sticky `Connecting...` state on startup failures
- separate config, runtime, and diagnostics-facing failures in the UI
- show in-app logs, diagnostics, Xray version, and binary path
- restore previous system proxy settings on disconnect, failure, or next launch after stale state
- provide menu bar quick actions
- build `.app`, `.pkg`, `.dmg`, and `.zip` release artifacts locally
- run lightweight automated tests for parser, persistence, config generation, and transfer flows

Still intentionally out of scope:

- no Apple `NetworkExtension` packet tunnel implementation yet
- no native VPN interface/tunnel status in macOS
- no App Store-specific entitlement flow in this pass
- no backend, analytics, auth, subscriptions, or updater

## Requirements

- macOS 13+
- Xcode 15+
- Xray core binary for macOS

## Project Structure

- `/Users/egormasasin/Desktop/VLESSAPP/Package.swift`: Swift Package entry
- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/VLESSApp.swift`: app entry and scene wiring
- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Models/`: profile, connection, persistence, editor, and backup models
- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/ViewModels/AppViewModel.swift`: product state, profile flows, connection lifecycle, packaging-facing UX state
- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Services/`:
  - `XrayClientService.swift`: parsing, config generation, config validation, process lifecycle, binary inspection
  - `SystemProxyService.swift`: macOS proxy setup/restore
  - `ProxySessionStoreService.swift`: stale proxy recovery between launches
  - `ProfileStoreService.swift`: app state persistence
  - `ProfileTransferService.swift`: export / backup / restore helpers
  - `ConnectionDiagnosticsService.swift`: ping, IP, and diagnostics snapshotting
  - `LaunchAtLoginService.swift`: launch-at-login support
- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Views/`: SwiftUI UI
- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Utilities/`: constants, theme, logging helpers
- `/Users/egormasasin/Desktop/VLESSAPP/Tests/VLESSAppTests/`: automated tests
- `/Users/egormasasin/Desktop/VLESSAPP/scripts/`: release packaging and verification helpers

## Open In Xcode

1. Open `/Users/egormasasin/Desktop/VLESSAPP/Package.swift` in Xcode.
2. Select the `VLESSApp` executable scheme.
3. Build and run.

## Build And Test From Terminal

```bash
cd /Users/egormasasin/Desktop/VLESSAPP
swift build
swift test
```

Current test coverage includes:

- VLESS parsing
- config generation
- persisted state round-trip and backwards compatibility
- profile backup/restore payloads
- multiple-link import parsing

## Xray Binary Discovery

TUANETBOX looks for `xray` in this order:

1. `XRAY_EXECUTABLE=/absolute/path/to/xray`
2. common system paths such as `/opt/homebrew/bin/xray` and `/usr/local/bin/xray`
3. `~/Library/Application Support/TUANETBOX/bin/xray`
4. legacy fallback: `~/Library/Application Support/VLESSApp/bin/xray`
5. bundled resources under `Resources/xray/xray`

When a bundled Xray binary is found, TUANETBOX installs it into:

- `~/Library/Application Support/TUANETBOX/bin/xray`

The app also checks:

- whether the binary exists
- whether it is executable
- which Xray version is available

The binary must be executable:

```bash
chmod +x /path/to/xray
```

## Profile Import, Export, And Backup

Accepted VLESS format example:

```text
vless://UUID@server.example.com:443?encryption=none&security=tls&type=ws&host=cdn.example.com&path=%2Fws&sni=server.example.com#Office
```

Supported and normalized fields include:

- `id`
- `address`
- `port`
- `security`
- `type` / `network`
- `sni` / `servername`
- `flow`
- `path`
- `host`
- `serviceName`
- `allowInsecure`
- `alpn`
- REALITY-related fields such as `fp`, `pbk`, `sid`, `spx`

Notes:

- multiple VLESS links can be pasted at once, one per line
- unsupported parameters are preserved as metadata and surfaced as warnings
- common aliases such as `xhttp`, `h2`, and `xtls` are normalized where possible
- invalid and duplicate profiles are rejected before save when possible
- selected profile export writes link text
- backup / restore uses JSON

## Local Runtime Ports

When connected, TUANETBOX exposes:

- SOCKS5: `127.0.0.1:10808`
- HTTP: `127.0.0.1:10809`

## Proxy Modes

Connection modes:

- `System`: TUANETBOX enables macOS SOCKS/HTTP/HTTPS proxy on the active service and restores previous state on disconnect/failure
- `Manual`: TUANETBOX runs local Xray only and leaves routing up to the user/app

Sticky proxy protection:

- proxy state is snapshotted before enable
- rollback is attempted on disconnect and runtime failure
- stale proxy session state is also cleaned on the next launch if the app did not exit cleanly

## Runtime Reliability Notes

Production-oriented safeguards currently implemented:

- generated Xray config is validated before launch with `xray run -test`
- startup failures move the UI out of `Connecting...`
- connect attempts are not auto-looped
- disconnect path force-terminates Xray if graceful stop does not finish in time
- app shutdown attempts proxy restore and Xray cleanup
- config errors, runtime errors, and diagnostics/network-facing issues are surfaced separately in UI state

## Release Packaging

Build local release artifacts:

```bash
cd /Users/egormasasin/Desktop/VLESSAPP
chmod +x scripts/package_release.sh scripts/verify_release_bundle.sh
./scripts/package_release.sh
./scripts/verify_release_bundle.sh /Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.app
```

Outputs:

- `/Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.app`
- `/Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.pkg`
- `/Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.dmg`
- `/Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.zip`

Notes:

- local release packaging uses ad-hoc signing by default
- the verify script strips Desktop/file-provider xattrs before checking exported `.app`
- for public macOS distribution you still need proper Developer ID signing and notarization

## Developer ID And Notarization

For public distribution you still need:

- `Developer ID Application`
- `Developer ID Installer`
- notarization with `notarytool`

Relevant scripts:

- `/Users/egormasasin/Desktop/VLESSAPP/scripts/package_release.sh`
- `/Users/egormasasin/Desktop/VLESSAPP/scripts/notarize_release.sh`

Example flow:

```bash
cd /Users/egormasasin/Desktop/VLESSAPP
APP_SIGN_IDENTITY="Developer ID Application: YOUR NAME (TEAMID)" \
INSTALLER_SIGN_IDENTITY="Developer ID Installer: YOUR NAME (TEAMID)" \
DMG_SIGN_IDENTITY="Developer ID Application: YOUR NAME (TEAMID)" \
./scripts/package_release.sh

xcrun notarytool store-credentials TUANETBOX_NOTARY \
  --apple-id "you@example.com" \
  --team-id "TEAMID" \
  --password "app-specific-password"

NOTARY_KEYCHAIN_PROFILE="TUANETBOX_NOTARY" \
./scripts/notarize_release.sh /Users/egormasasin/Desktop/VLESSAPP/dist/TUANETBOX.pkg
```

## Future Work Boundary

The current architecture is intentionally split so the present mode remains a proxy-based desktop client, while the next major extension point is a separate `NetworkExtension` path.

Not implemented in this pass:

- `NetworkExtension` packet tunnel lifecycle
- entitlement and App Store review-specific integration
- native VPN tunnel status / system tunnel interface
- advanced transport/security mapping for every Xray combination

Search for `TODO` in:

- `/Users/egormasasin/Desktop/VLESSAPP/Sources/VLESSApp/Services/XrayClientService.swift`

Those markers show where the current subprocess/proxy mode should later be swapped for tunnel lifecycle.

## Current Known Limitations

- still a proxy-based client, not a full packet-tunnel VPN app
- diagnostics are pragmatic, but not deep network telemetry
- not every Xray transport/security edge case is mapped yet
- launch-at-login should be validated from `/Applications` in real release installs
- public distribution still needs Developer ID signing and notarization
