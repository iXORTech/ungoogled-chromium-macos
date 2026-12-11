# Linux cross-build results

Machine: AMD Ryzen 7 PRO 4750U (8 cores / 16 threads), 14 GB RAM + 14.8 GB zram swap, 458 GB free on /home; CachyOS (kernel 7.2.9-2-cachyos)
Repo: 9f14cd8 (upstream ungoogled-software/ungoogled-chromium-macos HEAD), branch linux-cross; Chromium 158.0.8127.88; SDK 26.5 (25F70, Command Line Tools, same as maintainer's `build.sh -s .../MacOSX26.5.sdk`) with Xcode 27.1 (27A9275) version.plist
Repo path: ~/ungoogled-chromium-macos-test/ungoogled-chromium-macos (fresh clone; no earlier clone on this PC)

| Date | Phase | What | Outcome | Time | Notes / log file |
| --- | --- | --- | --- | --- | --- |
| 2026-12-09 | 0 | Machine check | 14 GB RAM, under the 32 GB guidance: fast profile only, reduced ninja -j | - | missing: go, node, npm, quilt, pigz, gperf, tmux |
| 2026-12-09 | 1 | pacman install | blocked: sudo needs a password over SSH; asked the maintainer | - | |
| 2026-12-09 | 2 | greadlink -> readlink fallback, set_quilt_vars BASH_SOURCE | done; sourcing tested from bash and zsh in another cwd | - | commit 9aee242 |
| 2026-12-09 | 1 | pacman -S | failed: stale package DB (mirror 404s); maintainer asked to use `pacman -Syu --needed ...` | - | |
| 2026-12-09 | 2 | Chromium clone (`retrieve_and_unpack_resource.py -g arm64`) | failed in `gclient sync` (CIPD race, see below) after git clone of src | 5m14s | build/logs/clone-20261209-*.log |
| 2026-12-09 | 1 | pacman -Syu --needed (by maintainer) | ok | - | |
| 2026-12-09 | 2 | Chromium clone, retry 1 | ok (src 20 GB, incl. PGO profiles) | 3m08s | build/logs/clone-retry1-*.log |
| 2026-12-09 | 1 | esbuild 0.28.2, tsc 7.0.2 via npm into $UCM_TOOLS/npm | ok | <1m | |
| 2026-12-09 | 1 | mig (markmentovai/bootstrap_cmds cross_platform @ f337e60), README steps = guide steps | ok: $UCM_TOOLS/mig/bin/{mig,migcom} | <1m | build/logs/mig-build.log |
| 2026-12-09 | 2 | Patch-update workflow (merge, quilt push -a, validate_config, pop, validate_patches, unmerge, check_patch_files) | **ok**: 133 patches apply with no offset/fuzz; validators pass; git status clean under patches/ | ~1m | build/logs/patch-workflow-20261209-192216.log |
| 2026-12-09 | 4 | Verified paths: node `third_party/node/linux/node-linux-x64`; Dawn go `tools/golang/linux-amd64/bin/go` (cipd_deps.get_cipd_platform); mig `//third_party/mig/bin/{mig,migcom}` (crashpad util/BUILD.gn host_os == "linux") | ok | - | |
| 2026-12-09 | 4 | `retrieve_and_unpack_resource.py -p arm64` (Linux branch) | ok: libclang_rt.osx.a in place; rustc host x86_64-unknown-linux-gnu (1.101.0-nightly 2026-10-15, LLVM 23.1.4); rustlib has aarch64-apple-darwin; node v24.12.0; all llvm tools present | 3m27s | build/logs/toolchain-arm64-*.log |
| 2026-12-09 | 5 | `build_linux.sh arm64 prepare` (clone check, prune, patches, domain substitution, fix_homebrew_paths) | ok; no /opt/homebrew left; esbuild -> native @esbuild/linux-x64 ELF, tsc -> npm typescript 7.0.2 | 3m16s | build/logs/stage-prepare-arm64-*.log |
| 2026-12-09 | 5 | (rerun after reboot) toolchain -p arm64; gn bootstrap | ok; gn 2603 (938087829fcb) | 1m26s + 1m06s | build/logs/pre-configure-arm64-20261209-1937.log |
| 2026-12-09 | 5 | `tools/rust/build_bindgen.py --skip-test` | **failed**: Linux-only ncursesw download hits a domain-substituted URL; asked maintainer | 37s | same log |
| 2026-12-09 | 5 | bindgen via linux-cross/build_bindgen_no_ncursesw.py (maintainer chose: skip ncursesw) | failed: needs Debian sysroot (not fetched) -> wrapper uses host `/`; then link failed: release lld needs libicu*.so.70 | 29s | build/logs/bindgen-crubit-arm64-*.log |
| 2026-12-09 | 4 | toolchain -p arm64 with host-lld fallback | ok: bin/lld -> /usr/bin/lld (LLD 23.1.5); host link and ld64.lld arm64 Mach-O link tested | ~3m | build/logs/toolchain-arm64-*.log |
| 2026-12-09 | 3 | SDK export (Mac) + setup_hermetic_xcode.sh + sdk_info.py | ok: sdk_path .../MacOSX26.5.sdk exists, xcode_version_int 2710 | - | build/sdk-args.gn |
| 2026-12-09 | 5 | `build_linux.sh arm64 configure` (esbuild module, gn bootstrap, bindgen wrapper, crubit, gn gen --fail-on-unused-args) | ok: 39645 targets; cc_bindings_from_rs loads via $ORIGIN rpath; use_relative_vtables_abi already false by default | 1m04s | build/logs/stage-configure-arm64-20261209-2000.log |
| 2026-12-09 | 6 | `build_linux.sh arm64 build` (-j8, fast profile) | failed at start: `third_party/gperf/cipd/bin/gperf` missing | 0s | build/logs/ninja-arm64-20261209-2001.log |
| 2026-12-09 | 6 | gperf fix; `ninja -n` dry run plans all 68568 steps | ok | - | commit e00ca85 |
| 2026-12-09/10 | 6 | `build_linux.sh arm64 build` (-j8, fast profile) in tmux, 20:02 -> 04:56 | **ok**: 68568/68568, 0 FAILED, peak load ~9, no OOM | 8h54m (32038 s) | build/logs/ninja-arm64-20261209-2002.log |
| 2026-12-10 | 7 | Inspect output | Chromium.app 377 MB; main exe + Chromium Framework (255 MB) arm64 Mach-O, LC_BUILD_VERSION sdk 26.5 minos 13.0, LC_CODE_SIGNATURE (linker ad-hoc); framework Versions/158.0.8127.88 with symlinks; 8 helper apps + crashpad handler; otool -L only /System, /usr/lib and @executable_path; Info.plist: io.ungoogled-software.ungoogled-chromium, DTSDKName macosx26.5, DTXcode 2710, NSLocalNetworkUsageDescription present; chromedriver arm64 | - | |
| 2026-12-10 | 7 | `build_linux.sh arm64 package` | ok: build/Chromium-arm64-linux-cross.tar.gz, 160 MB, 926 entries, sha256 b86801f8982d0c323bbc4d52d13e35117bbc9da788e774dc2ca487771eb6d5d4 | 1s | |
| 2026-12-10 | - | Scripts ported to Python (`build_linux.py`, `linux-cross/*.py`); `setup_tools.py` tested in a scratch `UCM_TOOLS` | ok | - | |
| 2026-12-10/11 | 6 | `build_linux.py arm64` prepare, toolchain, configure, build, package (-j8, release flags: ThinLTO, PGO phase 2, symbol_level 1) in tmux; build 16:41 -> 02:25 | **ok** on the first attempt: 68568/68568, 0 FAILED, no retry needed for the ThinLTO link | 9h44m (35052 s); whole run 9h52m | build/logs/ninja-arm64-20261210-1641.log |
| 2026-12-11 | 7 | Inspect and package | Chromium.app 376 MB; main exe arm64 Mach-O; Chromium Framework 241 MiB; build/Chromium-arm64-linux-cross.tar.gz 167 MiB, sha256 1707d15bd6ee5fddb9073a66857311b4b3fb2e4e700011633fcdcd5aae920e23. Disk after the build: build/src 46 GB (out/ 17 GB), download_cache 3.1 GB, SDK store 0.9 GB, tools 47 MB. Not yet run on the Mac | 1s | |
| 2026-12-10 | B | Checkpoint B: maintainer ran test_on_mac.sh on the MacBook (Apple Silicon) | **passed**: "Runs and works well" | | |
| 2026-12-11 | - | `export_sdk_from_mac.py` run on the MacBook, tarball compared with the one made by the old shell script | ok: same 49,731 entries (types and sizes), identical `version.plist`; file contents not compared | | |
| 2026-12-11 | 6 | Chromium 159.0.8154.58 update tested with `build_linux.py arm64 --fast` (-j8, SDK 26.5), 04:39 -> 15:05 | failed twice on patch problems, both fixed in the update branch: `-falloc-token-mode` unknown to LLVM 23 (first compile step), then undefined `enterprise_connectors::CdpActorSessionTracker` at the `Chromium Framework` link after 68,116 of 69,136 steps | about 10h25m | build/logs/ninja-arm64-20261211-0439.log |
| 2026-12-11 | 6, 7 | `enterprise_cdp_attribution=false`; `configure build package`, remaining 2,513 steps | **ok**: Chromium.app 379 MB, 159.0.8154.58, main exe arm64 Mach-O; tarball 169 MB, sha256 1dc49a99279a004f9d710fa9616d87dd8414486b95028aa150fbcdd812a91d95 | about 30m | build/logs/ninja-arm64-20261211-1511.log |
| 2026-12-11 | B | Maintainer ran the 159 fast build with `test_on_mac.py` on the MacBook, including the wait/clean-up prompt and `--use-mock-keychain` | **passed**: "Works fine!" | | |

## Problems and fixes

### No git identity on the PC
- Set repo-local `user.name`/`user.email` in the clone so commits can be made. Change with `git config user.name ...` if wanted.

### gclient sync: CIPD install race on Linux
- Symptom: `Failed to install infra/tools/luci/led/linux-amd64: writing to instance cache: lstat .../depot_tools/.cipd_bin/.cipd/tmp/dl_2881755836/...: no such file or directory` (also luci-auth, prpc), then `.cipd_bin/luci-auth: No such file or directory` and `DownloadGoogleStorage` exits 127.
- Cause (suspected): depot_tools bootstraps its CIPD tools lazily; parallel GCS downloads in gclient race on the first install. Not a cross-build issue as such.
- Fix: retry (clone.py reuses the src checkout).

### Wrapping set_quilt_vars.sh in a `set -e` script
- Symptom: script exits 1 right after `source devutils/set_quilt_vars.sh` (and with `set -u`: `LESS: unbound variable`).
- Cause: its last line `[ -n "$LESS" ... ] && export ...` returns 1 when LESS is unset. Harmless interactively (as the README uses it). Pre-existing, not Linux-specific.
- Fix: none in the repo; use `source devutils/set_quilt_vars.sh || true` under `set -e`.

### Observation: leftover full Rust tarball under rustlib (pre-existing, also on macOS)
- `downloads-*-rustlib.ini` uses a 4-level `strip_leading_dirs`; ungoogled-chromium's tar extractor unpacks the whole archive and only moves the deepest dir's contents, leaving `rustc/lib/rustlib/rust-nightly-aarch64-apple-darwin/` (1.6 GB, includes a macOS libLLVM.dylib). Harmless; not changed.

### libLLVM on the Linux Rust nightly
- `llvm-tools-preview/lib/rustlib/x86_64-unknown-linux-gnu/lib/` has `libLLVM.so.23.1-rust-1.101.0-nightly` plus a 44-byte `libLLVM-23-rust-1.101.0-nightly.so` (linker script). Both moved into the host std lib dir, mirroring the macOS libLLVM.dylib move; rustc itself uses its own copy in `rustc/lib`.

### Appendix E draft: Linux tsc_binary and native esbuild
- `typescript_vars.gni`'s `host_os == "linux"` branch points at `//third_party/typescript/linux-amd64/src/lib/tsc`, which is not in the tree (no devtools prebuilts are fetched). fix_homebrew_paths now rewrites that line too.
- npm's `bin/esbuild` is a Node wrapper; Homebrew's is the native binary. ESBUILD_BINARY_PATH and bundle.gni now use `node_modules/@esbuild/linux-x64/bin/esbuild`.
- Fix: build_linux.sh (commit 1912286).

### build_bindgen.py: ncursesw download blocked by domain substitution (Linux host only)
- Symptom: `Downloading https://chrome-infra-packages.8pp2p8t.qjz9zk/dl/infra/3pp/static_libs/ncursesw/linux-amd64/+/version:2@6.0.chromium.1` -> `urlopen error [Errno -2] Name or service not known`.
- Cause: on Linux hosts build_bindgen.py fetches a static ncursesw from CIPD (`CIPD_DOWNLOAD_URL` in tools/rust/build_rust.py). Domain substitution rewrote chrome-infra-packages.appspot.com. macOS hosts never take this path.
- Status: maintainer chose to skip the download. Why it is safe: `llvm-config --system-libs --link-static` of LLVM 23.1.0 is `-lrt -ldl -lm -lz libzstd.a -lxml2` (no tinfo/ncurses; LLVM dropped terminfo in 19), and build_bindgen.py only adds -I/-L for ncursesw, skipped when the fetch returns None.
- Fix: linux-cross/build_bindgen_no_ncursesw.py wrapper (no change to build/src), used by build_linux.sh.

### bindgen: Debian sysroot required on Linux hosts
- Symptom: `RuntimeError: .../third_party/llvm-build-tools/debian_bullseye_amd64_sysroot not found.  Run tools/rust/build_rust.py first.`
- Cause: tools/rust/host_tools.py builds Linux host tools against Chromium's Debian sysroot (for portability of toolchain packages), downloaded by build_rust.py, which this flow never runs.
- Fix: same wrapper returns `/` as sysroot (like use_sysroot = false). No download.

### The LLVM 23.1.0 Linux release's lld cannot load on CachyOS
- Symptom: `ld.lld: error while loading shared libraries: libicui18n.so.70` -> `clang: error: unable to execute command`.
- Cause: the release is built on Ubuntu 22.04; lld NEEDs libicu{i18n,uc,data}.so.70 directly. CachyOS has ICU 78. Also broken but unused: c-index-test, llvm-mt, lldb*. clang, clang++, llvm-ar, libclang.so, dsymutil and llvm-* tools load fine.
- Fix: retrieve_and_unpack_resource.py points bin/lld at the host lld if (and only if) the release's cannot run and the host's has the same major version. Here: CachyOS lld 23.1.5. Difference from CI: linker 23.1.5 instead of 23.1.0 (compiler unchanged).

### Blink gperf on Linux hosts
- Symptom: `ninja: error: '../../third_party/gperf/cipd/bin/gperf', needed by 'gen/third_party/blink/renderer/platform/color_data.cc', missing and no known rule to make it`
- Cause: third_party/blink/renderer/build/scripts/scripts.gni uses Xcode's gperf when host_os == "mac", else a CIPD prebuilt that is not fetched.
- Fix: retrieve_and_unpack_resource.py links the system gperf (GNU gperf 3.3; Xcode ships 3.0.x) there (commit e00ca85).

## Mac test results (from the maintainer)
## Differences from the CI build

Known by construction (fast profile, first build):
- ThinLTO off, PGO off (chrome_pgo_phase = 0), symbol_level 0, no dSYMs (CI: ThinLTO, PGO phase 2, symbol_level 1).
- Linker: CachyOS lld 23.1.5 instead of LLVM 23.1.0's lld (compiler is the same upstream clang 23.1.0).
- No Metal compiler: ANGLE compiles its internal Metal shaders at run time (expected).
- Signing: linker ad-hoc signatures only; test_on_mac.sh re-signs ad hoc. No per-helper entitlements (sign_and_package_app.sh not used).
- bindgen built against the host system instead of the Debian sysroot (host tool only).
## Open questions
