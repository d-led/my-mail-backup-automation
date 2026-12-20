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
mkdir -p "$BACKUP_APP/Contents/MacOS"
mkdir -p "$BACKUP_APP/Contents/Resources"

# Write the relative-path backup script inside the .app bundle
cat << 'EOF' > "$BACKUP_APP/Contents/MacOS/backup_runner"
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
if pgrep -f "$SOURCE_PROFILE" >/dev/null 2>&1; then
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

# Strip trailing slash and create a dedicated mirror subfolder
DEST_PARENT="${DEST_PARENT%/}"
BUNDLE_NAME="$(basename "$SOURCE_BUNDLE")"
DEST_MIRROR="$DEST_PARENT/${BUNDLE_NAME}_Backup"
DEST_DELETED="$DEST_PARENT/${BUNDLE_NAME}_Deleted_Or_Changed/$(date +"%Y%m%d_%H%M%S")"

# Prevent backing up a folder into itself
if [[ "$DEST_MIRROR" == "$SOURCE_BUNDLE"* ]]; then
  osascript -e 'display alert "Invalid Destination" message "You cannot back up the portable folder into itself. Please choose a different drive or folder." as critical'
  exit 1
fi

mkdir -p "$DEST_MIRROR"

osascript -e 'display notification "Syncing App, Launcher, Profile, and Maildir inboxes..." with title "Thunderbird Backup Started"'

# 4. Run incremental rsync mirror
if ! rsync -a \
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
  "$SOURCE_BUNDLE/" "$DEST_MIRROR/"; then
  osascript -e 'display alert "Backup Failed" message "An error occurred while copying files. Check available space and drive permissions." as critical'
  exit 1
fi

# Clean up empty deleted-items folder if nothing changed
rmdir "$DEST_DELETED" 2>/dev/null || true
rmdir "$DEST_PARENT/${BUNDLE_NAME}_Deleted_Or_Changed" 2>/dev/null || true

# Clear quarantine flags on the cloned apps
xattr -dr com.apple.quarantine "$DEST_MIRROR/Launch Thunderbird.app" 2>/dev/null || true
xattr -dr com.apple.quarantine "$DEST_MIRROR/Thunderbird.app" 2>/dev/null || true

osascript -e "display alert \"Backup Complete\" message \"Full runnable clone saved to:\n$DEST_MIRROR\""
EOF

chmod +x "$BACKUP_APP/Contents/MacOS/backup_runner"

# Create Info.plist
cat << 'EOF' > "$BACKUP_APP/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://apple.com">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>backup_runner</string>
  <key>CFBundleIdentifier</key>
  <string>org.portable.thunderbird.backup</string>
  <key>CFBundleName</key>
  <string>Backup Thunderbird</string>
  <key>CFBundleIconFile</key>
  <string>thunderbird</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSUIElement</key>
  <true/>
</dict>
</plist>
EOF

# Reuse Thunderbird's icon if available
if [[ -f "$TB_APP/Contents/Resources/thunderbird.icns" ]]; then
  cp "$TB_APP/Contents/Resources/thunderbird.icns" "$BACKUP_APP/Contents/Resources/thunderbird.icns"
fi

xattr -dr com.apple.quarantine "$BACKUP_APP" 2>/dev/null || true

echo "Done! Double-click 'Backup Thunderbird' inside $TARGET_DIR anytime to clone your setup."
