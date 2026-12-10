# Building on Linux

Build a test version of the macOS `Chromium.app` on a Linux x86-64 PC.

**Why:** a full build keeps a Mac busy for hours. With this, patches can be updated and
compiled on any Linux PC, and the Mac is only needed for a few minutes at the end, to
run the result.

**What it is for:** checking that patches apply, that the code compiles, and that the
browser runs. It is not for releases: those are still built, signed and notarized by CI
on macOS.

**Status:** tested on CachyOS (Arch Linux), building arm64.

## How it works

Building for macOS from another system needs three things. Chromium's own build files
support all three on Linux, so nothing here patches the build system:

| What is needed | Where it comes from |
| --- | --- |
| A compiler that produces macOS code | The same LLVM version as the macOS build, in its Linux release (`downloads-linux-x86-64.ini`) |
| The macOS SDK (headers and library stubs) | Copied from a Mac once, then linked into `build/src/build/mac_files/xcode_binaries` |
| A linker that writes macOS binaries | `ld64.lld`, part of LLVM |

The rest of `build_linux.sh` stands in for tools the macOS build takes from Xcode or
Homebrew:

| Tool | On macOS | On Linux |
| --- | --- | --- |
| `esbuild`, `tsc` | Homebrew | npm, installed by `setup_tools.sh` |
| `mig` | Xcode | built from [bootstrap_cmds](https://github.com/markmentovai/bootstrap_cmds) by `setup_tools.sh` |
| `gperf`, `go` | Xcode, Homebrew | distribution packages |
| macOS compiler runtime | part of the macOS LLVM tarball | copied out of that same tarball |

Pruning, patches, domain substitution and the GN flags are the same as in `build.sh`.

## Steps

1. **Install packages.** On Arch Linux:

    ```sh
    sudo pacman -S --needed base-devel git python ninja go nodejs npm quilt rsync zstd xz pigz autoconf automake bison flex gperf unzip lld tmux
    ```

    Other distributions need the same tools (not tested).

2. **Install the helper tools** (no root needed, goes to `~/.local/opt/ucm-tools`):

    ```sh
    ./linux-cross/setup_tools.sh
    ```

3. **Get the SDK from a Mac.** On the Mac, once per SDK version:

    ```sh
    ./linux-cross/export_sdk_from_mac.sh
    ```

    Copy the resulting `macos-sdk-<version>.tar.xz` to the PC. The SDK is Apple's:
    keep it private and out of the repository.

4. **Build.** It takes hours, so run it inside `tmux`:

    ```sh
    UCM_SDK_TARBALL=~/macos-sdk-26.5.tar.xz ./build_linux.sh arm64
    ```

    The result is `build/Chromium-arm64-linux-cross.tar.gz`. Use `x86_64` for Intel Macs.

5. **Test on the Mac.** Copy the tarball and `test_on_mac.sh` over, then:

    ```sh
    ./test_on_mac.sh Chromium-arm64-linux-cross.tar.gz
    ```

    It unpacks the app, signs it ad hoc and launches it with a temporary profile.

## Useful options

- **Fast build.** `UCM_FAST=1` turns off ThinLTO, PGO and symbols
  (`args.fast.gn`). This is the profile for day-to-day patch work. Without it, the
  build uses the same optimization flags as releases, which takes longer and is only
  needed to check that an update also builds in that configuration.
- **One stage at a time.** `./build_linux.sh arm64 build` reruns only the compile.
  The stages are `prepare`, `toolchain`, `configure`, `build` and `package`. `prepare`
  resets `build/src`, so run `toolchain` again after it.
- **Less memory.** `UCM_JOBS=4` lowers the number of parallel compile jobs (default 8).

## Updating patches on Linux

Follow "Developer info → Updating" in the main README. Only step 2 differs: fetch the
source with `./retrieve_and_unpack_resource.py -g arm64` (quilt needs nothing more).

## Differences from a CI build

None of these matter for a test build:

- No signing beyond the linker's ad-hoc signature, no notarization and no `.dmg`.
- No dSYM files are produced. The binaries are stripped as usual.
- No Metal compiler: ANGLE compiles its internal shaders at run time instead of
  shipping them precompiled.
- If the LLVM release's `lld` cannot start on your distribution (it needs an old
  libicu), the distribution's `lld` of the same major version is used instead.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `gclient sync` fails with CIPD errors on the first clone | Run the `prepare` stage again; it reuses the checkout |
| `no LLD <n>.x was found in PATH` | Install your distribution's `lld` with the same major version as `downloads-linux-x86-64.ini` |
| A compile or link gets killed | Out of memory: lower `UCM_JOBS`, add swap, or use `UCM_FAST=1` |
| `mig` or `migcom` not found | Run `./linux-cross/setup_tools.sh` |
