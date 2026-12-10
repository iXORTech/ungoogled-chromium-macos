#!/usr/bin/env bash
# Build ungoogled-chromium for macOS on a Linux x86-64 PC. See linux-cross/README.md.
# Does the same steps as build.sh, in stages that can be run one at a time:
#   UCM_SDK_TARBALL=/path/macos-sdk-26.5.tar.xz ./build_linux.sh [arm64|x86_64] [stage...]
# Stages: prepare toolchain configure build package (default: all, in order)
# Rerunning prepare re-clones/resets build/src, so toolchain must run after it.
# Environment:
#   UCM_SDK_TARBALL  SDK tarball made by linux-cross/export_sdk_from_mac.sh (toolchain stage)
#   UCM_TOOLS        where linux-cross/setup_tools.sh installed esbuild, tsc and mig
#   UCM_SDK          where the SDK tarball gets unpacked
#   UCM_JOBS         ninja -j (default 8: Chromium needs about 2 GB RAM per job at peaks)
#   UCM_FAST=1       configure without ThinLTO, PGO and symbols (linux-cross/args.fast.gn)
set -euxo pipefail

_root_dir="$(dirname "$(readlink -f "$0")")"
_src_dir="$_root_dir/build/src"
_main_repo="$_root_dir/ungoogled-chromium"
_arch="${1:-arm64}"
[[ $# -gt 0 ]] && shift
if [[ $# -gt 0 ]]; then _stages=("$@"); else _stages=(prepare toolchain configure build package); fi
case "$_arch" in arm64|x86_64) ;; *) echo "Unknown arch: $_arch" >&2; exit 1 ;; esac
: "${UCM_TOOLS:=$HOME/.local/opt/ucm-tools}"
: "${UCM_SDK:=$HOME/.local/share/macos-sdk}"
: "${UCM_JOBS:=8}"
export UCM_TOOLS
export PATH="$UCM_TOOLS/npm/bin:$PATH"
_llvm_bin="$_src_dir/third_party/llvm-build/Release+Asserts/bin"
_logs="$_root_dir/build/logs"; mkdir -p "$_logs"

# Native esbuild binary, like Homebrew's /opt/homebrew/bin/esbuild (npm's
# bin/esbuild is a Node wrapper).
_esbuild_native() {
  local e
  e="$(dirname "$(readlink -f "$(command -v esbuild)")")/../node_modules/@esbuild/linux-x64/bin/esbuild"
  [[ -x "$e" ]] || e="$(dirname "$(readlink -f "$(command -v esbuild)")")/../../@esbuild/linux-x64/bin/esbuild"
  [[ -x "$e" ]] || { echo "native esbuild not found" >&2; exit 1; }
  readlink -f "$e"
}

fix_homebrew_paths() {
  # Linux-only overlay: the macOS patches hard-code Homebrew tool paths
  # (fix-esbuild.patch, fix-typescript.patch). Run in $_src_dir after patching.
  local esb tsc
  esb="$(_esbuild_native)"; tsc="$(readlink -f "$(command -v tsc)")"
  local dt=third_party/devtools-frontend/src
  local files=(
    $dt/scripts/build/esbuild.js
    $dt/scripts/build/ninja/bundle.gni
    $dt/scripts/devtools_paths.py
    $dt/third_party/typescript/typescript.py
    $dt/scripts/build/typescript/typescript_vars.gni
  )
  sed -i "s#/opt/homebrew/bin/esbuild#$esb#g; s#/opt/homebrew/bin/tsc#$tsc#g" "${files[@]:1}"
  # esbuild.js builds the path with path.join('/', 'opt', 'homebrew', 'bin', binaryName).
  python3 -I - "$esb" "${files[0]}" <<'EOF'
import re, sys
esb, path = sys.argv[1], sys.argv[2]
s = open(path).read()
new = re.sub(r"path\.join\(\s*'/',\s*'opt',\s*'homebrew',\s*'bin',\s*binaryName,\s*\)",
             repr(esb), s)
if new == s:
    sys.exit("esbuild.js: Homebrew path pattern not found; check fix-esbuild.patch")
open(path, 'w').write(new)
EOF
  # On a Linux host the host_os == "linux" branch is used; it points at a
  # prebuilt tsc that is not in the tree.
  python3 -I - "$tsc" "${files[4]}" <<'EOF'
import sys
tsc, path = sys.argv[1], sys.argv[2]
s = open(path).read()
old = 'tsc_binary = "//third_party/typescript/linux-amd64/src/lib/tsc"'
if s.count(old) != 1:
    sys.exit("typescript_vars.gni: linux tsc_binary line not found")
open(path, 'w').write(s.replace(old, f'tsc_binary = "{tsc}"'))
EOF
  if grep -n "/opt/homebrew" "${files[@]}"; then
    echo "Homebrew paths left in devtools-frontend files" >&2; exit 1
  fi
}

stage_prepare() {
  rm -rf "$_src_dir/out" || true
  mkdir -p "$_root_dir/build/download_cache"
  "$_root_dir/retrieve_and_unpack_resource.py" -g "$_arch"
  mkdir -p "$_src_dir/out/Default"
  python3 "$_main_repo/utils/prune_binaries.py" "$_src_dir" "$_main_repo/pruning.list"
  python3 "$_main_repo/utils/patches.py" apply "$_src_dir" "$_main_repo/patches" "$_root_dir/patches"
  python3 "$_main_repo/utils/domain_substitution.py" apply -r "$_main_repo/domain_regex.list" \
    -f "$_main_repo/domain_substitution.list" "$_src_dir"
  (cd "$_src_dir" && fix_homebrew_paths)
}

stage_toolchain() {
  "$_root_dir/retrieve_and_unpack_resource.py" -p "$_arch"   # Linux branch
  "$_root_dir/linux-cross/setup_hermetic_xcode.sh" "${UCM_SDK_TARBALL:?set UCM_SDK_TARBALL}" \
    "$_src_dir" "$UCM_SDK" > "$_root_dir/build/sdk-args.gn"
}

stage_configure() {
  cd "$_src_dir"
  mkdir -p out/Default
  cat "$_main_repo/flags.gn" "$_root_dir/flags.macos.gn" \
      "$_root_dir/linux-cross/args.linux-cross.gn" "$_root_dir/build/sdk-args.gn" > out/Default/args.gn
  if [[ ${UCM_FAST:-0} == 1 ]]; then cat "$_root_dir/linux-cross/args.fast.gn" >> out/Default/args.gn; fi
  if [[ $_arch == arm64 ]]; then echo 'target_cpu = "arm64"' >> out/Default/args.gn
  else echo 'target_cpu = "x64"' >> out/Default/args.gn; fi

  # Same esbuild module step as build.sh, with the Linux esbuild.
  local v m
  v="$(esbuild --version)"; m="$_root_dir/build/esbuild-node/node_modules/esbuild"
  if [[ ! -f "$m/package.json" ]] || [[ "$(node -p 'require(process.argv[1]).version' "$m/package.json")" != "$v" ]]; then
    npm install --prefix "$_root_dir/build/esbuild-node" --no-save --package-lock=false --no-bin-links \
      --ignore-scripts --omit=optional --no-audit --no-fund "esbuild@$v"
  fi
  rm -rf third_party/devtools-frontend/src/node_modules/esbuild
  ln -s "$m" third_party/devtools-frontend/src/node_modules/esbuild

  CC="$_llvm_bin/clang" CXX="$_llvm_bin/clang++" AR="$_llvm_bin/llvm-ar" \
    ./tools/gn/bootstrap/bootstrap.py -o out/Default/gn --skip-generate-buildfiles
  # Same as build.sh's ./tools/rust/build_bindgen.py, minus the Linux-only
  # ncursesw download (blocked by domain substitution, unneeded with LLVM 23).
  python3 "$_root_dir/linux-cross/build_bindgen_no_ncursesw.py" --skip-test
  "$_root_dir/build_crubit.sh"
  ./out/Default/gn gen out/Default --fail-on-unused-args
}

stage_build() {
  cd "$_src_dir"
  ninja -j"$UCM_JOBS" -C out/Default chrome chromedriver 2>&1 | tee "$_logs/ninja-$_arch-$(date +%Y%m%d-%H%M).log"
}

stage_package() {
  local out="$_root_dir/build/Chromium-$_arch-linux-cross.tar.gz"
  # tar keeps the framework symlinks; zip without -y would not.
  tar -C "$_src_dir/out/Default" -cf - Chromium.app | pigz > "$out"
  ls -lh "$out"
}

for s in "${_stages[@]}"; do "stage_$s"; done
