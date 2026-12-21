#!/bin/zsh
set -euo pipefail

if [[ $# -lt 1 ]]; then
  if [[ -n "${MAIL_BACKUP_DIR:-}" ]]; then
    set -- "$MAIL_BACKUP_DIR"
  else
    echo "Usage: $0 /path/to/ThunderbirdPortable"
    echo "   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable $0"
    echo "Example: $0 /Volumes/MySSD/ThunderbirdPortable"
    exit 1
  fi
fi

TARGET_DIR="$(cd "$1" && pwd)"
BACKUP_APP="$TARGET_DIR/Backup Thunderbird.app"
TB_APP="$TARGET_DIR/Thunderbird.app"

if [[ ! -d "$TARGET_DIR/Profile" ]]; then
  echo "Error: Could not find 'Profile' inside $TARGET_DIR"
  echo "Run setup_portable_thunderbird.zsh on this folder first."
  exit 1
fi

echo "Building double-clickable backup app in: $BACKUP_APP"
rm -rf "$BACKUP_APP"
WORK_DIR="$(mktemp -d)"
WORK_APP="$WORK_DIR/Backup Thunderbird.app"
trap 'rm -rf "$WORK_DIR"' EXIT
osacompile -o "$WORK_APP" \
  -e 'set appPath to POSIX path of (path to me)' \
  -e 'with timeout of 86400 seconds' \
  -e '  do shell script "/bin/zsh " & quoted form of (appPath & "Contents/Resources/backup_runner.sh")' \
  -e 'end timeout'

# Write the relative-path backup script; the AppleScript applet below runs it
cat << 'EOF' > "$WORK_APP/Contents/Resources/backup_runner.sh"
#!/bin/zsh
set -euo pipefail

# Resolve the portable bundle folder containing this app
SOURCE_BUNDLE="$(cd "$(dirname "$0")/../../.." && pwd)"
SOURCE_PROFILE="$SOURCE_BUNDLE/Profile"

# 1. Verify Profile exists
if [[ ! -d "$SOURCE_PROFILE" ]] || [[ -z "$(ls -A "$SOURCE_PROFILE" 2>/dev/null)" ]]; then
  osascript -e 'display alert "Backup Aborted" message "Could not find a non-empty Profile folder next to Backup Thunderbird.app." as critical'
  exit 1
fi

# 2. Abort if Thunderbird is currently running against this profile
if pgrep -f "thunderbird -profile $SOURCE_PROFILE" >/dev/null 2>&1; then
  osascript -e 'display alert "Thunderbird Is Still Open" message "Please quit Thunderbird (Cmd + Q) before running a backup so your mail databases are not copied mid-write." as warning'
  exit 1
fi

# 3. Ask user to choose the destination folder via native macOS Finder dialog
DEST_PARENT=$(osascript << 'APPLESCRIPT' 2>/dev/null || true
try
  set chosenFolder to choose folder with prompt "Select your Backup Drive or Destination Folder for the Thunderbird Portable Clone:"
  return POSIX path of chosenFolder
on error
  return ""
end try
APPLESCRIPT
)

# Exit cleanly if user clicked Cancel
if [[ -z "$DEST_PARENT" ]]; then
  exit 0
fi

# Strip trailing slash and create a dedicated backup subfolder
DEST_PARENT="${DEST_PARENT%/}"
BUNDLE_NAME="$(basename "$SOURCE_BUNDLE")"
DEST_MIRROR="$DEST_PARENT/${BUNDLE_NAME}_Backup"

# Prevent backing up into the source or around it
if [[ "$DEST_MIRROR/" == "$SOURCE_BUNDLE/"* || "$SOURCE_BUNDLE/" == "$DEST_MIRROR/"* ]]; then
  osascript -e 'display alert "Invalid Destination" message "You cannot back up the portable folder into itself. Please choose a different drive or folder." as critical'
  exit 1
fi

mkdir -p "$DEST_MIRROR"

osascript -e 'display notification "Syncing App, Launcher, Profile, and Maildir inboxes..." with title "Thunderbird Backup Started"'

# 4. Copy the bundle incrementally without deleting anything in the backup
# Mail removed from the source (e.g. deleted on the server) stays in the backup.
if ! rsync -a \
  --exclude="Profile/.parentlock" \
  --exclude="Profile/parent.lock" \
  --exclude="Profile/lock" \
  --exclude="Profile/cache2/" \
  --exclude="Profile/startupCache/" \
  --exclude="Profile/shader-cache/" \
  --exclude="Profile/crashes/" \
  --exclude="Profile/minidumps/" \
  "$SOURCE_BUNDLE/" "$DEST_MIRROR/"; then
  osascript -e 'display alert "Backup Failed" message "An error occurred while copying files. Check available space and drive permissions." as critical'
  exit 1
fi

# Clear quarantine flags on the cloned apps
/usr/bin/xattr -dr com.apple.quarantine "$DEST_MIRROR/Launch Thunderbird.app" 2>/dev/null || true
/usr/bin/xattr -dr com.apple.quarantine "$DEST_MIRROR/Thunderbird.app" 2>/dev/null || true

osascript -e "display alert \"Backup Complete\" message \"Full runnable clone saved to:\n$DEST_MIRROR\""
EOF

chmod +x "$WORK_APP/Contents/Resources/backup_runner.sh"

PLIST="$WORK_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string org.portable.thunderbird.backup" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier org.portable.thunderbird.backup" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string Backup Thunderbird" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :CFBundleName Backup Thunderbird" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :LSUIElement true" "$PLIST"
if [[ -f "$TB_APP/Contents/Resources/thunderbird.icns" ]]; then
  cp "$TB_APP/Contents/Resources/thunderbird.icns" "$WORK_APP/Contents/Resources/thunderbird.icns"
  /usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string thunderbird" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :CFBundleIconFile thunderbird" "$PLIST"
fi
codesign --force --deep -s - "$WORK_APP" >/dev/null 2>&1 || true

rm -rf "$BACKUP_APP"
cp -R -X "$WORK_APP" "$BACKUP_APP"
rm -rf "$WORK_DIR"

/usr/bin/xattr -dr com.apple.quarantine "$BACKUP_APP" 2>/dev/null || true

echo "Done! Double-click 'Backup Thunderbird' inside $TARGET_DIR anytime to clone your setup."
