#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MarkItDown Mac"
APP_VERSION="${APP_VERSION:-0.1.1}"
APP_BUILD="${APP_BUILD:-2}"
ARCH="${ARCH:-$(uname -m)}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
BUILD_DIR="$ROOT_DIR/build"
RELEASE_DIR="$ROOT_DIR/release"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
STAGING_DIR="$BUILD_DIR/dmg-staging"
DMG_BASENAME="MarkItDown-Mac-${APP_VERSION}-macos-${ARCH}"
DMG_PATH="$RELEASE_DIR/$DMG_BASENAME.dmg"
CHECKSUM_PATH="$DMG_PATH.sha256"

command -v hdiutil >/dev/null || {
  echo "hdiutil is required to package a DMG" >&2
  exit 1
}

command -v shasum >/dev/null || {
  echo "shasum is required to generate a checksum" >&2
  exit 1
}

mkdir -p "$RELEASE_DIR"

APP_VERSION="$APP_VERSION" \
APP_BUILD="$APP_BUILD" \
SWIFT_CONFIGURATION=release \
SIGN_APP=1 \
"$ROOT_DIR/script/build_and_run.sh" --build-only >/dev/null

rm -rf "$STAGING_DIR" "$DMG_PATH" "$CHECKSUM_PATH"
mkdir -p "$STAGING_DIR"
cp -R "$APP_BUNDLE" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

hdiutil create \
  -volname "$APP_NAME $APP_VERSION" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

(
  cd "$RELEASE_DIR"
  shasum -a 256 "$(basename "$DMG_PATH")" >"$(basename "$CHECKSUM_PATH")"
)

echo "$DMG_PATH"
