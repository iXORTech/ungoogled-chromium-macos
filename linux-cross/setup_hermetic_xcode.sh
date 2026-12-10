#!/usr/bin/env bash
# Unpacks the tarball from export_sdk_from_mac.sh into the hermetic Xcode
# layout Chromium reads on non-Mac hosts, and prints matching GN args.
#   setup_hermetic_xcode.sh <macos-sdk-X.Y.tar.xz> <chromium_src_dir> [sdk_store_dir]
set -euo pipefail

tarball="$(readlink -f "$1")"
src_dir="$(readlink -f "$2")"
store="${3:-$HOME/.local/share/macos-sdk}"

name="$(basename "$tarball" .tar.xz)"
dest="$store/$name"
if [[ ! -d "$dest/xcode" ]]; then
  mkdir -p "$dest"
  tar -C "$dest" -xJf "$tarball"
fi

sdks="$dest/xcode/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs"
sysver="$sdks/MacOSX.sdk/System/Library/CoreServices/SystemVersion.plist"
read -r sdk_version sdk_build < <(python3 -I - "$sysver" <<'EOF'
import plistlib, sys
with open(sys.argv[1], 'rb') as f:
    p = plistlib.load(f)
print(p['ProductVersion'], p['ProductBuildVersion'])
EOF
)
ln -sfn MacOSX.sdk "$sdks/MacOSX$sdk_version.sdk"
mkdir -p "$dest/xcode/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin"

mkdir -p "$src_dir/build/mac_files"
ln -sfn "$dest/xcode" "$src_dir/build/mac_files/xcode_binaries"

cat <<EOF
# Hermetic Xcode: $src_dir/build/mac_files/xcode_binaries -> $dest/xcode
use_system_xcode = false
mac_sdk_official_version = "$sdk_version"
mac_sdk_official_build_version = "$sdk_build"
mac_sdk_official_universal_version = "$sdk_version"
mac_sdk_official_universal_build_version = "$sdk_build"
EOF
