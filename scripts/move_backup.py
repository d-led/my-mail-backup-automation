#!/usr/bin/env python3
"""
Moves a portable Thunderbird bundle to another drive or folder.

Run from inside the bundle:
  python3 /Volumes/OldDrive/ThunderbirdPortable/move_backup.py /Volumes/NewDrive/ThunderbirdPortable

Copies the bundle (the source is left untouched), fixes the absolute paths in
the copied prefs.js, repoints the ~/Applications link and the Dock entry at
the new location, and checks free space and a running Thunderbird first.
"""

import os
import pathlib
import plistlib
import shutil
import subprocess
import sys
import tempfile
import urllib.parse

import repair_paths

EXCLUDED_DIRS = ("cache2", "startupCache", "shader-cache", "crashes", "minidumps")
EXCLUDED_FILES = (".parentlock", "parent.lock", "lock")


def tree_size(root: pathlib.Path) -> int:
    return sum(f.stat().st_size for f in root.rglob("*") if f.is_file())


def copy_bundle(source: pathlib.Path, destination: pathlib.Path):
    if os.name == "nt":
        args = ["robocopy", str(source), str(destination), "/E", "/R:2", "/W:2", "/NP"]
        for name in EXCLUDED_DIRS:
            args += ["/XD", str(source / "Profile" / name)]
        for name in EXCLUDED_FILES:
            args += ["/XF", str(source / "Profile" / name)]
        if subprocess.run(args).returncode >= 8:
            raise SystemExit("Error: robocopy failed")
        return

    args = ["rsync", "-a"]
    for name in EXCLUDED_DIRS:
        args += ["--exclude", f"Profile/{name}/"]
    for name in EXCLUDED_FILES:
        args += ["--exclude", f"Profile/{name}"]
    args += [f"{source}/", f"{destination}/"]
    if subprocess.run(args).returncode != 0:
        raise SystemExit("Error: rsync failed")


def update_applications_symlink(source_launcher: pathlib.Path, destination_launcher: pathlib.Path) -> bool:
    link = pathlib.Path.home() / "Applications" / "Launch Thunderbird.app"
    if not link.is_symlink() or link.resolve() != source_launcher.resolve():
        return False
    link.unlink()
    link.symlink_to(destination_launcher)
    return True


def update_dock_entry(source_launcher: pathlib.Path, destination_launcher: pathlib.Path) -> bool:
    if sys.platform != "darwin":
        return False

    def entry_path(url: str) -> str:
        return urllib.parse.unquote(url.removeprefix("file://")).rstrip("/")

    source_key = str(source_launcher).rstrip("/")
    with tempfile.TemporaryDirectory() as tmp:
        exported = pathlib.Path(tmp) / "dock.plist"
        updated = pathlib.Path(tmp) / "new.plist"
        if subprocess.run(["defaults", "export", "com.apple.dock", str(exported)]).returncode != 0:
            raise SystemExit("Error: could not read the Dock preferences")
        dock = plistlib.loads(exported.read_bytes())
        changed = False
        for entry in dock.get("persistent-apps", []):
            file_data = entry.get("tile-data", {}).get("file-data", {})
            url = file_data.get("_CFURLString", "")
            if entry_path(url) != source_key:
                continue
            if url.startswith("file://"):
                file_data["_CFURLString"] = "file://" + urllib.parse.quote(f"{destination_launcher}/")
            else:
                file_data["_CFURLString"] = str(destination_launcher)
            changed = True
        if not changed:
            return False
        updated.write_bytes(plistlib.dumps(dock, fmt=plistlib.FMT_XML))
        if subprocess.run(["defaults", "import", "com.apple.dock", str(updated)]).returncode != 0:
            raise SystemExit("Error: could not write the Dock preferences")
    return True


def main():
    if len(sys.argv) < 2:
        print("Usage: python3 move_backup.py /path/to/NewBundleLocation")
        print("Example: python3 move_backup.py /Volumes/APFSDrive/ThunderbirdPortable")
        sys.exit(1)

    source = pathlib.Path(__file__).resolve().parent
    source_profile = source / "Profile"
    if not source_profile.is_dir():
        raise SystemExit(f"Error: run this from inside a portable bundle (no Profile next to {__file__})")

    destination = pathlib.Path(sys.argv[1]).expanduser().resolve()
    if destination == source or source in destination.parents:
        raise SystemExit("Error: destination must not be inside the source bundle")
    if destination.exists() and any(destination.iterdir()):
        raise SystemExit(f"Error: destination is not empty: {destination}")

    if os.name == "posix" and subprocess.run(
        ["pgrep", "-f", f"thunderbird -profile {source_profile}"], capture_output=True
    ).returncode == 0:
        raise SystemExit("Error: Thunderbird is running against this profile. Quit Thunderbird first.")

    needed = tree_size(source)
    destination.mkdir(parents=True, exist_ok=True)
    free = shutil.disk_usage(destination).free
    if free < needed:
        raise SystemExit(
            f"Error: not enough free space on {destination}: need {needed / 1e9:.2f} GB, have {free / 1e9:.2f} GB"
        )

    copy_bundle(source, destination)
    repair_paths.repair_profile(destination / "Profile")

    source_launcher = source / "Launch Thunderbird.app"
    destination_launcher = destination / "Launch Thunderbird.app"
    updated = []
    if source_launcher.is_dir():
        if update_applications_symlink(source_launcher, destination_launcher):
            updated.append("~/Applications link")
        if update_dock_entry(source_launcher, destination_launcher):
            updated.append("Dock entry")

    print("")
    print(f"Moved to: {destination}")
    print(f"Source left untouched: {source}")
    if updated:
        print("Updated: " + ", ".join(updated) + " (restart the Dock to refresh: killall Dock)")
    else:
        print("No ~/Applications link or Dock entry pointed at the old location.")
    if os.name == "nt":
        print("Re-run add_shortcut.ps1 for the new path.")
    print("Next: point MAIL_BACKUP_DIR at the new path, open Launch Thunderbird, then delete the old bundle yourself.")


if __name__ == "__main__":
    main()
