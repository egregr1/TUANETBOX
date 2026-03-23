#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
DEFAULT_ARTIFACT="$DIST_DIR/TUANETBOX.pkg"
ARTIFACT_PATH="${1:-$DEFAULT_ARTIFACT}"
NOTARY_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-${2:-}}"

if [[ -z "$NOTARY_PROFILE" ]]; then
  echo "Set NOTARY_KEYCHAIN_PROFILE or pass it as the second argument." >&2
  exit 1
fi

if [[ ! -f "$ARTIFACT_PATH" ]]; then
  echo "Artifact not found: $ARTIFACT_PATH" >&2
  exit 1
fi

echo "==> Submitting for notarization"
xcrun notarytool submit "$ARTIFACT_PATH" \
  --keychain-profile "$NOTARY_PROFILE" \
  --wait

echo "==> Stapling ticket"
xcrun stapler staple "$ARTIFACT_PATH"

echo "==> Validating stapled artifact"
xcrun stapler validate "$ARTIFACT_PATH"

echo "==> Notarization complete"
echo "Artifact: $ARTIFACT_PATH"
