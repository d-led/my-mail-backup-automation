#!/usr/bin/env python3
"""
Repairs hardcoded absolute drive/volume paths inside a portable Thunderbird
Profile based on its actual current location on disk.

Usage:
  python3 repair_paths.py /Volumes/NewDriveName/ThunderbirdPortable/Profile
  MAIL_BACKUP_DIR=/Volumes/NewDriveName/ThunderbirdPortable python3 repair_paths.py

A copy sits next to Profile/ inside the bundle; there it needs no argument:
  python3 /Volumes/NewDriveName/ThunderbirdPortable/repair_paths.py
"""

import os
import re
import shutil
import sys
import pathlib
from datetime import datetime


def normalize_path(path: str) -> str:
    return path.replace("\\", "/").rstrip("/")


def escape_pref_path(path: str) -> str:
    return path.replace("\\", "\\\\").replace('"', '\\"')


def unescape_pref_path(value: str) -> str:
    return value.replace("\\\\", "\\")


def repair_profile(profile_dir: pathlib.Path):
    if not profile_dir.is_dir():
        print(f"Error: Profile directory not found: {profile_dir}")
        sys.exit(1)

    actual_profile = str(profile_dir.resolve())
    actual_normalized = normalize_path(actual_profile)
    prefs_file = profile_dir / "prefs.js"

    if not prefs_file.is_file():
        print(f"Error: prefs.js not found in {profile_dir}")
        sys.exit(1)

    # Backup prefs.js before modifying
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    backup_prefs = profile_dir / f"prefs.js.pre_repair_{stamp}.bak"
    shutil.copy2(prefs_file, backup_prefs)

    text = prefs_file.read_text(encoding="utf-8", errors="replace")

    # 1. Detect any old absolute Profile path prefix stored in *.directory prefs
    # Matches patterns like: user_pref("mail.server.server1.directory", "/Volumes/OldSSD/.../Profile/ImapMail/...");
    dir_pref_re = re.compile(
        r'^(user_pref\("[^"]+\.directory",\s*")([^"]+)("\);)',
        re.MULTILINE,
    )

    repaired_count = 0

    def rewrite_dir_pref(match):
        nonlocal repaired_count
        prefix, stored_path, suffix = match.groups()
        old_normalized = normalize_path(unescape_pref_path(stored_path))

        # If it already points to the exact current profile path, keep it
        if old_normalized == actual_normalized or old_normalized.startswith(actual_normalized + "/"):
            return match.group(0)

        # Extract the relative subpath inside Profile (e.g., ImapMail/... or Mail/...)
        marker_match = re.search(r"/(ImapMail|Mail|calendar-data|storage)(/.*)?$", old_normalized)
        if marker_match:
            new_normalized = actual_normalized + marker_match.group(0)
        elif old_normalized.endswith("/Profile"):
            # It pointed directly to the root of the old Profile folder
            new_normalized = actual_normalized
        else:
            # Fallback: drop the stale absolute line so Thunderbird uses its sibling '-rel' ([ProfD]) pref
            repaired_count += 1
            return ""

        new_path = new_normalized if os.sep == "/" else new_normalized.replace("/", os.sep)
        repaired_count += 1
        return f"{prefix}{escape_pref_path(new_path)}{suffix}"

    new_text = dir_pref_re.sub(rewrite_dir_pref, text)

    # Clean up any blank lines left behind if a fallback removal occurred
    new_text = re.sub(r"\n{3,}", "\n\n", new_text)

    if new_text != text:
        prefs_file.write_text(new_text, encoding="utf-8")
        print(f"Repaired {repaired_count} absolute path entry(s) in prefs.js -> {actual_profile}")
    else:
        backup_prefs.unlink(missing_ok=True)
        print("All paths in prefs.js already match the current SSD location.")

    # 2. Remove stale folder cache files that store old absolute paths
    # Thunderbird automatically regenerates these on next startup from prefs.js
    for cache_name in ("folderCache.json", "panacea.dat"):
        cache_file = profile_dir / cache_name
        if cache_file.exists():
            cache_file.unlink()
            print(f"Cleared stale path cache: {cache_name}")


def profile_dir_from_args(argv):
    if len(argv) >= 2:
        return pathlib.Path(argv[1])
    backup_dir = os.environ.get("MAIL_BACKUP_DIR")
    if backup_dir:
        return pathlib.Path(backup_dir) / "Profile"
    bundled_profile = pathlib.Path(__file__).resolve().parent / "Profile"
    if bundled_profile.is_dir():
        return bundled_profile
    print("Usage: python3 repair_paths.py /path/to/ThunderbirdPortable/Profile")
    print("   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable python3 repair_paths.py")
    sys.exit(1)


if __name__ == "__main__":
    repair_profile(profile_dir_from_args(sys.argv))
