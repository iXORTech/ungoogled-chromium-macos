#!/usr/bin/env bash
# Run on the Mac once per Xcode/SDK update. Packs the macOS SDK and Xcode's
# version.plist into macos-sdk-<ver>.tar.xz for setup_hermetic_xcode.sh.
# Keep the tarball private: Apple's SDK license applies.
set -euo pipefail

#   export_sdk_from_mac.sh [out_dir] [sdk_path]
# sdk_path defaults to xcrun's macosx SDK; pass the same path as build.sh -s
# (e.g. /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk) to match.

out_dir="${1:-$PWD}"
developer_dir="$(xcode-select -p)"
if [[ $# -ge 2 ]]; then
  sdk_path="$2"
  if [[ ! -f "$sdk_path/SDKSettings.plist" ]]; then
    echo "Not a macOS SDK: $sdk_path" >&2; exit 1
  fi
  sdk_version="$(plutil -extract Version raw "$sdk_path/SDKSettings.plist")"
else
  sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
  sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
fi
sdk_real="$(cd "$sdk_path" && pwd -P)"

staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
mkdir -p "$staging/xcode/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs"

version_plist="$developer_dir/../version.plist"   # Xcode.app/Contents/version.plist
if [[ -f "$version_plist" ]]; then
  cp "$version_plist" "$staging/xcode/Contents/version.plist"
else
  # Command Line Tools only: Chromium needs an Xcode version; use the SDK's.
  echo "No Xcode found; writing a version.plist that reports $sdk_version" >&2
  cat > "$staging/xcode/Contents/version.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleShortVersionString</key><string>$sdk_version</string>
<key>ProductBuildVersion</key><string>CLT</string>
</dict></plist>
EOF
fi

cp -a "$sdk_real" "$staging/xcode/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
tarball="$out_dir/macos-sdk-$sdk_version.tar.xz"
COPYFILE_DISABLE=1 tar -C "$staging" -cJf "$tarball" xcode   # no ._* AppleDouble files
echo "Wrote $tarball"
echo "Copy it to the Linux PC, e.g.: scp '$tarball' linuxpc:.local/share/macos-sdk/"
