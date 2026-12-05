#!/usr/bin/env bash
# Builds RAMDeck in release mode and wraps the binary in RAMDeck.app.
#
# Usage:  scripts/bundle.sh [--universal] [--output DIR]
#   --universal   build for arm64 and x86_64 (needs a full Xcode install, not just the CLT)
#   --output DIR  where to put RAMDeck.app (default: the repository root)
#
# Signing: ad-hoc by default, which is enough to run locally. Set SIGN_IDENTITY to a
# "Developer ID Application: …" identity to sign for distribution.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "bundle.sh needs macOS: RAMDeck uses AppKit and SwiftUI." >&2
    exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT_DIR="$ROOT"
ARCH_FLAGS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --universal) ARCH_FLAGS=(--arch arm64 --arch x86_64); shift ;;
        --output) OUTPUT_DIR="$2"; shift 2 ;;
        -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

cd "$ROOT"

echo "==> Building release binary"
swift build -c release --product RAMDeck ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c release --product RAMDeck ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"
BINARY="$BIN_DIR/RAMDeck"
[[ -x "$BINARY" ]] || { echo "Expected binary not found at $BINARY" >&2; exit 1; }

APP="$OUTPUT_DIR/RAMDeck.app"
echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/RAMDeck"
cp "$ROOT/Support/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

echo "==> Signing (${SIGN_IDENTITY:-ad-hoc})"
codesign --force --options runtime --timestamp=none --sign "${SIGN_IDENTITY:--}" "$APP"
codesign --verify --strict "$APP"

echo
echo "Built $APP"
echo "Run it:            open \"$APP\""
echo "Install it:        mv \"$APP\" /Applications/   (needed for Launch at Login)"
echo "Try sample data:   \"$APP/Contents/MacOS/RAMDeck\" --demo"
