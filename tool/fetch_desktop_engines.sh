#!/usr/bin/env bash
# Downloads sing-box and Xray-core for the current macOS/Linux machine into
# desktop/engine/<platform>/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OS="$(uname -s)"
ARCH="$(uname -m)"

case "$OS" in
  Darwin) PLATFORM=macos ;;
  Linux)  PLATFORM=linux ;;
  *) echo "Unsupported OS: $OS" >&2; exit 1 ;;
esac

case "$ARCH" in
  x86_64|amd64) SB_ARCH=amd64; XR_ARCH=64 ;;
  arm64|aarch64) SB_ARCH=arm64; XR_ARCH=arm64-v8a ;;
  *) echo "Unsupported architecture: $ARCH" >&2; exit 1 ;;
esac

DEST="$ROOT/desktop/engine/$PLATFORM"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$DEST"

SB_URL="https://github.com/SagerNet/sing-box/releases/download/v1.14.10/sing-box-1.14.10-${PLATFORM}-${SB_ARCH}.tar.gz"
if [[ "$PLATFORM" == "linux" ]]; then
  XR_URL="https://github.com/XTLS/Xray-core/releases/download/v26.11.9/Xray-linux-${XR_ARCH}.zip"
else
  XR_URL="https://github.com/XTLS/Xray-core/releases/download/v26.11.9/Xray-macos-${XR_ARCH}.zip"
fi

echo "Downloading sing-box (${PLATFORM}/${SB_ARCH})..."
curl -L --fail --silent --show-error -o "$TMP/sing-box.tar.gz" "$SB_URL"
tar -xzf "$TMP/sing-box.tar.gz" -C "$TMP"
SB_DIR="$(find "$TMP" -maxdepth 1 -type d -name 'sing-box-*' | head -n 1)"
cp "$SB_DIR/sing-box" "$DEST/sing-box"
chmod +x "$DEST/sing-box"

echo "Downloading Xray-core (${PLATFORM}/${XR_ARCH})..."
curl -L --fail --silent --show-error -o "$TMP/xray.zip" "$XR_URL"
unzip -q -o "$TMP/xray.zip" -d "$TMP/xray"
cp "$TMP/xray/xray" "$DEST/xray"
chmod +x "$DEST/xray"
for f in geoip.dat geosite.dat; do
  [[ -f "$TMP/xray/$f" ]] && cp "$TMP/xray/$f" "$DEST/$f"
done

echo "Engines are ready in $DEST"
