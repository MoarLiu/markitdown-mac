#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="MarkItDown Mac"
PROCESS_NAME="MarkItDownMac"
BUNDLE_ID="com.moarliu.markitdownmac"
MIN_SYSTEM_VERSION="13.0"
APP_VERSION="${APP_VERSION:-0.1.1}"
APP_BUILD="${APP_BUILD:-2}"
SWIFT_CONFIGURATION="${SWIFT_CONFIGURATION:-debug}"
SIGN_APP="${SIGN_APP:-0}"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MACOS_DIR="$ROOT_DIR/macos-app"
DIST_DIR="$ROOT_DIR/dist"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$PROCESS_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"
RUNNER_DIST="$BUILD_DIR/pyinstaller-dist/markitdown-runner"
RUNNER_BINARY="$RUNNER_DIST/markitdown-runner"
PY_ENV="$BUILD_DIR/markitdown-python"
ICONSET_DIR="$BUILD_DIR/MarkItDownMac.iconset"
APP_ICON="$BUILD_DIR/MarkItDownMac.icns"

usage() {
  echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--build-only|--rebuild-runner]" >&2
}

ensure_python_runner() {
  if [[ "$MODE" == "--rebuild-runner" || "$MODE" == "rebuild-runner" ]]; then
    rm -rf "$RUNNER_DIST" "$BUILD_DIR/pyinstaller-work"
  fi

  if [[ -x "$RUNNER_BINARY" ]]; then
    return
  fi

  local python_bin
  python_bin="${PYTHON_BIN:-$(command -v python3 || true)}"
  if [[ -z "$python_bin" ]]; then
    echo "python3 is required to build the bundled runner" >&2
    exit 1
  fi

  "$python_bin" - <<'PY'
import sys
if sys.version_info < (3, 10):
    raise SystemExit("Python 3.10+ is required to build MarkItDown")
PY

  "$python_bin" -m venv "$PY_ENV"
  "$PY_ENV/bin/python" -m pip install --upgrade pip wheel setuptools
  "$PY_ENV/bin/python" -m pip install pyinstaller
  "$PY_ENV/bin/python" -m pip install "$ROOT_DIR/packages/markitdown[pptx,docx,xlsx,xls,pdf,outlook]"
  "$PY_ENV/bin/python" -m pip install "$ROOT_DIR/packages/markitdown-ocr[llm]"

  "$PY_ENV/bin/python" -m PyInstaller \
    --noconfirm \
    --clean \
    --onedir \
    --name markitdown-runner \
    --distpath "$BUILD_DIR/pyinstaller-dist" \
    --workpath "$BUILD_DIR/pyinstaller-work" \
    --specpath "$BUILD_DIR/pyinstaller-spec" \
    --collect-all markitdown \
    --collect-all markitdown_ocr \
    --collect-all magika \
    --collect-all charset_normalizer \
    --hidden-import openai \
    --hidden-import pypdfium2 \
    "$MACOS_DIR/Runner/markitdown_runner.py"
}

ensure_app_icon() {
  command -v iconutil >/dev/null || {
    echo "iconutil is required to build the app icon" >&2
    exit 1
  }

  command -v sips >/dev/null || {
    echo "sips is required to build the app icon" >&2
    exit 1
  }

  "${PYTHON_BIN:-python3}" "$ROOT_DIR/script/generate-app-icon.py" "$ICONSET_DIR" "$APP_ICON"
}

build_app() {
  command -v rsync >/dev/null || {
    echo "rsync is required to bundle the MarkItDown runner" >&2
    exit 1
  }

  ensure_python_runner
  ensure_app_icon

  swift build --package-path "$MACOS_DIR" -c "$SWIFT_CONFIGURATION"
  local swift_bin
  swift_bin="$(swift build --package-path "$MACOS_DIR" -c "$SWIFT_CONFIGURATION" --show-bin-path)/$PROCESS_NAME"

  rm -rf "$APP_BUNDLE"
  mkdir -p "$APP_MACOS" "$APP_RESOURCES/MarkItDownRunner"
  cp "$swift_bin" "$APP_BINARY"
  chmod +x "$APP_BINARY"
  cp "$APP_ICON" "$APP_RESOURCES/MarkItDownMac.icns"
  rsync -a --delete "$RUNNER_DIST/" "$APP_RESOURCES/MarkItDownRunner/"

  cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$PROCESS_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleIconFile</key>
  <string>MarkItDownMac</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$APP_BUILD</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

  if [[ "$SIGN_APP" == "1" ]]; then
    codesign --force --deep --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
  fi
}

stop_app() {
  pkill -x "$PROCESS_NAME" >/dev/null 2>&1 || true
}

open_app() {
  stop_app
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run|--build-only|build-only|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify|--rebuild-runner|rebuild-runner)
    build_app
    ;;
  *)
    usage
    exit 2
    ;;
esac

case "$MODE" in
  run|--rebuild-runner|rebuild-runner)
    open_app
    ;;
  --build-only|build-only)
    echo "$APP_BUNDLE"
    ;;
  --debug|debug)
    stop_app
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$PROCESS_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$PROCESS_NAME" >/dev/null
    ;;
esac
