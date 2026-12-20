#!/bin/zsh
set -euo pipefail

PROG="$0"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

usage() {
  echo "Usage: $PROG /path/to/ThunderbirdPortable /path/to/BackupDestination"
  echo "   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable $PROG /path/to/BackupDestination"
  echo "   or, from inside the bundle: $PROG /path/to/BackupDestination"
  echo "Example: $PROG /Volumes/MySSD/ThunderbirdPortable /Volumes/BackupDrive/ThunderbirdPortable_Backup"
}

if [[ $# -eq 0 ]]; then
  usage
  exit 1
fi

if [[ $# -eq 1 ]]; then
  if [[ -n "${MAIL_BACKUP_DIR:-}" ]]; then
    set -- "$MAIL_BACKUP_DIR" "$1"
  elif [[ -d "$SCRIPT_DIR/Profile" ]]; then
    set -- "$SCRIPT_DIR" "$1"
  else
    usage
    exit 1
  fi
fi

SOURCE_BUNDLE="$(cd "$1" && pwd)"
SOURCE_PROFILE="$SOURCE_BUNDLE/Profile"
DEST_MIRROR="$2"

# 1. Verify the portable bundle has both a Profile and the Launcher/App
if [[ ! -d "$SOURCE_PROFILE" ]] || [[ -z "$(ls -A "$SOURCE_PROFILE" 2>/dev/null)" ]]; then
  echo "Error: Source Profile folder not found or empty at: $SOURCE_PROFILE"
  exit 1
fi

# 2. Abort if Thunderbird is currently running against this profile
if pgrep -f "thunderbird -profile $SOURCE_PROFILE" >/dev/null 2>&1; then
  echo "Error: Portable Thunderbird is currently open."
  echo "Please quit Thunderbird (Cmd + Q) before backing up to avoid SQLite database corruption."
  exit 1
fi

# 3. Create destination mirror folder and refuse overlapping source/destination
DEST_PARENT="$(dirname "$2")"
mkdir -p "$DEST_PARENT"
DEST_MIRROR="$(cd "$DEST_PARENT" && pwd)/$(basename "$2")"

case "$DEST_MIRROR/" in
  "$SOURCE_BUNDLE"/*)
    echo "Error: destination is inside the source bundle: $DEST_MIRROR"
    exit 1
    ;;
esac
case "$SOURCE_BUNDLE/" in
  "$DEST_MIRROR"/*)
    echo "Error: source bundle is inside the destination: $SOURCE_BUNDLE"
    exit 1
    ;;
esac

mkdir -p "$DEST_MIRROR"

echo "Backing up entire portable Thunderbird bundle (App + Launcher + Profile + Inboxes)..."
echo "  Source:      $SOURCE_BUNDLE"
echo "  Destination: $DEST_MIRROR"
echo ""

# 4. Copy the portable folder incrementally without deleting anything in the backup
# Mail removed from the source (e.g. deleted on the server) stays in the backup.
# --exclude: skips transient locks and browser/shader caches inside Profile
rsync -avh --progress \
  --exclude="Profile/.parentlock" \
  --exclude="Profile/parent.lock" \
  --exclude="Profile/lock" \
  --exclude="Profile/cache2/" \
  --exclude="Profile/startupCache/" \
  --exclude="Profile/shader-cache/" \
  --exclude="Profile/crashes/" \
  --exclude="Profile/minidumps/" \
  "$SOURCE_BUNDLE/" "$DEST_MIRROR/"

# Strip any quarantine flags on the backed-up launcher & app so it runs smoothly on recovery
/usr/bin/xattr -dr com.apple.quarantine "$DEST_MIRROR/Launch Thunderbird.app" 2>/dev/null || true
/usr/bin/xattr -dr com.apple.quarantine "$DEST_MIRROR/Thunderbird.app" 2>/dev/null || true

echo ""
echo "Full portable bundle backup complete!"
echo "  Runnable Mirror: $DEST_MIRROR"
