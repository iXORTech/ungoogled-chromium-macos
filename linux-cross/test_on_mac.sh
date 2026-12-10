#!/usr/bin/env bash
# On the MacBook: unpack, ad-hoc sign and launch a Linux-built Chromium.app.
#   ./test_on_mac.sh Chromium-arm64-linux-cross.tar.gz [dest_dir]
set -euo pipefail
tarball="$1"; dest="${2:-$HOME/ucm-test}"
mkdir -p "$dest"; rm -rf "$dest/Chromium.app"
tar -xzf "$tarball" -C "$dest"
app="$dest/Chromium.app"
xattr -dr com.apple.quarantine "$app" 2>/dev/null || true   # only set if it came via a browser/AirDrop
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict --verbose=2 "$app"
"$app/Contents/MacOS/Chromium" --version
open -n "$app" --args --user-data-dir="$(mktemp -d)"
