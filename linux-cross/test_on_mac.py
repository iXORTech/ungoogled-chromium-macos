#!/usr/bin/env python3
"""Run on the Mac: unpack, ad-hoc sign and launch a Linux-built Chromium.app.

    test_on_mac.py Chromium-arm64-linux-cross.tar.gz [dest_dir]

The app starts with a new, temporary profile, so your own profile is not touched.
"""

import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def run(*cmd, check=True):
    print("+ " + " ".join(str(c) for c in cmd), flush=True)
    return subprocess.run([str(c) for c in cmd], check=check)


def main():
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("tarball", type=Path)
    parser.add_argument("dest_dir", nargs="?", type=Path, default=Path.home() / "ucm-test")
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("this script must run on macOS")

    app = args.dest_dir / "Chromium.app"
    args.dest_dir.mkdir(parents=True, exist_ok=True)
    if app.exists():
        shutil.rmtree(app)
    run("tar", "-xzf", args.tarball, "-C", args.dest_dir)

    # Only set if the tarball came through a browser or AirDrop.
    subprocess.run(["xattr", "-dr", "com.apple.quarantine", str(app)],
                   check=False, stderr=subprocess.DEVNULL)
    run("codesign", "--force", "--deep", "--sign", "-", app)
    run("codesign", "--verify", "--deep", "--strict", "--verbose=2", app)
    run(app / "Contents/MacOS/Chromium", "--version")
    profile = tempfile.mkdtemp(prefix="ucm-profile-")
    run("open", "-n", app, "--args", f"--user-data-dir={profile}")


if __name__ == "__main__":
    main()
