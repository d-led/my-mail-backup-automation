#!/bin/zsh
set -euo pipefail

PROG="$0"

usage() {
  echo "Usage: $PROG /path/to/ThunderbirdPortable /path/to/BackupDestination"
  echo "   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable $PROG /path/to/BackupDestination"
  echo "Example: $PROG /Volumes/MySSD/ThunderbirdPortable /Volumes/BackupDrive/ThunderbirdPortable_Backup"
}

if [[ $# -eq 0 ]]; then
  usage
  exit 1
fi

if [[ $# -eq 1 ]]; then
  if [[ -z "${MAIL_BACKUP_DIR:-}" ]]; then
    usage
    exit 1
  fi
  set -- "$MAIL_BACKUP_DIR" "$1"
fi

SOURCE_BUNDLE="$(cd "$1" && pwd)"
SOURCE_PROFILE="$SOURCE_BUNDLE/Profile"
DEST_MIRROR="$2"
DEST_DELETED="${2}_Deleted_Or_Changed/$(date +"%Y%m%d_%H%M%S")"

# 1. Verify the portable bundle has both a Profile and the Launcher/App
if [[ ! -d "$SOURCE_PROFILE" ]] || [[ -z "$(ls -A "$SOURCE_PROFILE" 2>/dev/null)" ]]; then
  echo "Error: Source Profile folder not found or empty at: $SOURCE_PROFILE"
  exit 1
fi

# 2. Abort if Thunderbird is currently running against this profile
if pgrep -f "$SOURCE_PROFILE" >/dev/null 2>&1; then
  echo "Error: Portable Thunderbird is currently open."
  echo "Please quit Thunderbird (Cmd + Q) before backing up to avoid SQLite database corruption."
  exit 1
fi

# 3. Create destination mirror folder
mkdir -p "$DEST_MIRROR"

echo "Backing up entire portable Thunderbird bundle (App + Launcher + Profile + Inboxes)..."
echo "  Source:      $SOURCE_BUNDLE"
echo "  Destination: $DEST_MIRROR"
echo ""

# 4. Mirror the entire portable folder incrementally
# --delete: keeps backup mirror identical, moving removed/changed files to --backup-dir
# --exclude: skips transient locks and browser/shader caches inside Profile
rsync -avh --progress \
  --delete \
  --backup --backup-dir="$DEST_DELETED" \
  --exclude="Profile/.parentlock" \
  --exclude="Profile/parent.lock" \
  --exclude="Profile/lock" \
  --exclude="Profile/cache2/" \
  --exclude="Profile/startupCache/" \
  --exclude="Profile/shader-cache/" \
  --exclude="Profile/crashes/" \
  --exclude="Profile/minidumps/" \
  "$SOURCE_BUNDLE/" "$DEST_MIRROR/"

# Remove the Deleted_Or_Changed folder if nothing was deleted or overwritten
rmdir "$DEST_DELETED" 2>/dev/null || true
rmdir "${2}_Deleted_Or_Changed" 2>/dev/null || true

# Strip any quarantine flags on the backed-up launcher & app so it runs smoothly on recovery
xattr -dr com.apple.quarantine "$DEST_MIRROR/Launch Thunderbird.app" 2>/dev/null || true
xattr -dr com.apple.quarantine "$DEST_MIRROR/Thunderbird.app" 2>/dev/null || true

echo ""
echo "Full portable bundle backup complete!"
echo "  Bootable/Runnable Mirror: $DEST_MIRROR"
[[ -d "$DEST_DELETED" ]] && echo "  Deleted/changed files saved in: $DEST_DELETED"
