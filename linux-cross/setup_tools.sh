#!/usr/bin/env bash
# Run once on the Linux PC (no root needed). Installs into $UCM_TOOLS the two
# kinds of tools that the macOS build takes from Homebrew or Xcode:
#   - esbuild and tsc (npm), used to build DevTools
#   - Apple's mig, built from Mark Mentovai's cross-platform port, used by crashpad
set -euo pipefail

: "${UCM_TOOLS:=$HOME/.local/opt/ucm-tools}"

npm install -g --prefix "$UCM_TOOLS/npm" esbuild typescript

if [[ ! -x "$UCM_TOOLS/mig/bin/mig" || ! -x "$UCM_TOOLS/mig/bin/migcom" ]]; then
  _mig_src="$UCM_TOOLS/src/bootstrap_cmds"
  if [[ ! -d "$_mig_src" ]]; then
    git clone --depth 1 --branch cross_platform \
      https://github.com/markmentovai/bootstrap_cmds "$_mig_src"
  fi
  cd "$_mig_src"
  autoreconf --install
  ./configure --prefix="$UCM_TOOLS/mig"
  make -j"$(nproc)"
  make install
fi

"$UCM_TOOLS/npm/bin/esbuild" --version
"$UCM_TOOLS/npm/bin/tsc" --version
ls "$UCM_TOOLS/mig/bin/mig" "$UCM_TOOLS/mig/bin/migcom"
