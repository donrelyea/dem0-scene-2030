#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/dist/dem0-scene-2030.app}"
ZIP_OUT="${2:-$ROOT/dist/dem0-scene-2030-macOS.zip}"

if [[ ! -d "$APP" ]]; then
  echo "App bundle not found: $APP" >&2
  exit 1
fi

have_all_secrets() {
  [[ -n "${MACOS_CERT_P12_BASE64:-}" \
    && -n "${MACOS_CERT_PASSWORD:-}" \
    && -n "${APPLE_API_KEY_P8_BASE64:-}" \
    && -n "${APPLE_API_KEY_ID:-}" \
    && -n "${APPLE_API_ISSUER_ID:-}" \
    && -n "${APPLE_TEAM_ID:-}" ]]
}

package_zip() {
  rm -f "$ZIP_OUT"
  ditto -c -k --keepParent "$APP" "$ZIP_OUT"
  echo "Packaged $ZIP_OUT"
}

if ! have_all_secrets; then
  echo "Signing secrets not fully present; applying ad-hoc signature and packaging zip."
  codesign --force --deep --sign - "$APP"
  codesign --verify --deep --strict "$APP" || true
  package_zip
  exit 0
fi

echo "==> Developer ID signing and notarization"
WORKDIR="$(mktemp -d)"
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT

KEYCHAIN="$WORKDIR/dem0-signing.keychain-db"
KEYCHAIN_PASSWORD="$(openssl rand -hex 16)"
CERT_P12="$WORKDIR/cert.p12"

echo "$MACOS_CERT_P12_BASE64" | base64 --decode > "$CERT_P12"
echo "$APPLE_API_KEY_P8_BASE64" | base64 --decode > "$WORKDIR/AuthKey_${APPLE_API_KEY_ID}.p8"

security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$CERT_P12" -k "$KEYCHAIN" -P "$MACOS_CERT_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security list-keychains -d user -s "$KEYCHAIN" login.keychain

IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | awk -F'\"' '/Developer ID Application/ {print $2; exit}')"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | awk -F'\"' 'NR==1 {print $2; exit}')"
fi
if [[ -z "$IDENTITY" ]]; then
  echo "No codesigning identity found in imported certificate." >&2
  exit 1
fi
echo "Using identity: $IDENTITY"

codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP"
codesign --verify --deep --strict "$APP"

NOTARY_ZIP="$WORKDIR/notarize.zip"
ditto -c -k --keepParent "$APP" "$NOTARY_ZIP"

xcrun notarytool submit "$NOTARY_ZIP" \
  --key "$WORKDIR/AuthKey_${APPLE_API_KEY_ID}.p8" \
  --key-id "$APPLE_API_KEY_ID" \
  --issuer "$APPLE_API_ISSUER_ID" \
  --wait

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
codesign --verify --deep --strict "$APP"
spctl --assess --type execute --verbose "$APP"

package_zip
echo "Signed, notarized, and stapled $APP"
