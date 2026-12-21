#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ $# -lt 1 ]]; then
  if [[ -n "${MAIL_BACKUP_DIR:-}" ]]; then
    set -- "$MAIL_BACKUP_DIR"
  else
    echo "Usage: $0 /path/to/target_folder"
    echo "   or: MAIL_BACKUP_DIR=/path/to/target_folder $0"
    echo "Example: $0 /Volumes/MySSD/ThunderbirdPortable"
    exit 1
  fi
fi

mkdir -p "$1"
TARGET_DIR="$(cd "$1" && pwd)"
APP_DEST="$TARGET_DIR/Thunderbird.app"
PROFILE_DIR="$TARGET_DIR/Profile"
LAUNCHER_APP="$TARGET_DIR/Launch Thunderbird.app"

echo "Setting up portable Thunderbird in: $TARGET_DIR"

# 1. Copy Thunderbird into the target folder, installing it first if missing
if [[ ! -d "$APP_DEST" ]]; then
  if [[ ! -d "/Applications/Thunderbird.app" ]]; then
    "$SCRIPT_DIR/install_thunderbird.zsh"
  fi
  echo "Copying Thunderbird.app from /Applications..."
  cp -R "/Applications/Thunderbird.app" "$APP_DEST"
else
  echo "Thunderbird.app already exists in target folder."
fi

# 2. Create the relative Profile folder and pre-seed portable defaults
mkdir -p "$PROFILE_DIR"
USER_JS="$PROFILE_DIR/user.js"

if [[ ! -f "$USER_JS" ]]; then
  echo "Creating user.js with Maildir & multi-account OAuth defaults..."
  cat << 'EOF' > "$USER_JS"
// Store every email as an individual file (Maildir) for safer SSD backups
user_pref("mail.serverDefaultStoreContractID", "@mozilla.org/msgstore/maildirstore;1");

// Isolate OAuth login popups so multiple Gmail/Hotmail/Yahoo accounts don't collide
user_pref("mailnews.oauth.usePrivateBrowser", true);

// Disable default mail client prompts on host Macs
user_pref("mail.shell.checkDefaultClient", false);
EOF
fi

# 3. Build the launcher as an AppleScript applet: macOS TCC blocks a zsh script
# app from removable volumes, but lets an applet request that permission
# (scoped to the app, unlike granting Full Disk Access to /bin/zsh)
# Built and signed on the local disk (signing fails on exFAT), then copied.
echo "Creating relative-path launcher with auto-healing: $LAUNCHER_APP"
rm -rf "$LAUNCHER_APP"
WORK_DIR="$(mktemp -d)"
WORK_APP="$WORK_DIR/Launch Thunderbird.app"
trap 'rm -rf "$WORK_DIR"' EXIT
osacompile -o "$WORK_APP" \
  -e 'set appPath to POSIX path of (path to me)' \
  -e 'with timeout of 86400 seconds' \
  -e '  do shell script "/bin/zsh " & quoted form of (appPath & "Contents/Resources/launcher.sh")' \
  -e 'end timeout'

cat << 'EOF' > "$WORK_APP/Contents/Resources/launcher.sh"
#!/bin/zsh
set -euo pipefail

# Resolve the parent folder containing both "Launch Thunderbird.app" and "Profile"
BASE_DIR="$(cd "$(dirname "$0")/../../.." && pwd)"
TB_BIN="$BASE_DIR/Thunderbird.app/Contents/MacOS/thunderbird"
PROFILE_PATH="$BASE_DIR/Profile"
BACKUP_ROOT="$BASE_DIR/Profile_Config_Backups"
PREFS_FILE="$PROFILE_PATH/prefs.js"

if [[ ! -x "$TB_BIN" ]]; then
  osascript -e 'display alert "Thunderbird.app Not Found" message "Ensure Thunderbird.app is in the same folder as Launch Thunderbird.app."'
  exit 1
fi

mkdir -p "$PROFILE_PATH"

# Bring the running instance to front instead of starting a second one
if pgrep -f "thunderbird -profile $PROFILE_PATH" >/dev/null 2>&1; then
  open -a "$BASE_DIR/Thunderbird.app"
  exit 0
fi

# Step A: Snapshot critical config & OAuth credential files (keep last 5)
if [[ -f "$PREFS_FILE" ]]; then
  STAMP="$(date +"%Y%m%d_%H%M%S")"
  SNAP_DIR="$BACKUP_ROOT/$STAMP"
  mkdir -p "$SNAP_DIR"
  for f in prefs.js user.js logins.json key4.db cert9.db pkcs11.txt; do
    [[ -f "$PROFILE_PATH/$f" ]] && cp "$PROFILE_PATH/$f" "$SNAP_DIR/"
  done
  # Prune backups older than the 5 most recent
  ls -1dt "$BACKUP_ROOT"/* 2>/dev/null | tail -n +6 | xargs rm -rf 2>/dev/null || true
fi

# Step B: Sanitize stale absolute volume paths in prefs.js so [ProfD] relative paths take over
if [[ -f "$PREFS_FILE" ]]; then
  /usr/bin/python3 - "$PREFS_FILE" "$PROFILE_PATH" << 'PYEOF'
import sys, re, pathlib

prefs_path = pathlib.Path(sys.argv[1])
current_profile = str(pathlib.Path(sys.argv[2]).resolve())
text = prefs_path.read_text(encoding="utf-8", errors="replace")

# Remove absolute directory prefs that point to an old drive/volume path
# Thunderbird automatically regenerates them from the relative "-rel" ([ProfD]) prefs
pattern = re.compile(
    r'^user_pref\("mail\.(?:server\.server\d+|root)\.directory",\s*"([^"]+)"\);\s*\n?',
    re.MULTILINE
)

def repl(match):
    saved_path = match.group(1)
    if not saved_path.startswith(current_profile):
        return ""
    return match.group(0)

cleaned = pattern.sub(repl, text)
if cleaned != text:
    prefs_path.write_text(cleaned, encoding="utf-8")
PYEOF
fi

# Step C: Launch Thunderbird detached with the relative profile path
nohup "$TB_BIN" -profile "$PROFILE_PATH" >/dev/null 2>&1 &
EOF

chmod +x "$WORK_APP/Contents/Resources/launcher.sh"

PLIST="$WORK_APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string org.portable.thunderbird.launcher" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier org.portable.thunderbird.launcher" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string Launch Thunderbird" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :CFBundleName Launch Thunderbird" "$PLIST"
/usr/libexec/PlistBuddy -c "Add :LSUIElement bool true" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :LSUIElement true" "$PLIST"
if [[ -f "$APP_DEST/Contents/Resources/thunderbird.icns" ]]; then
  cp "$APP_DEST/Contents/Resources/thunderbird.icns" "$WORK_APP/Contents/Resources/thunderbird.icns"
  /usr/libexec/PlistBuddy -c "Delete :CFBundleIconName" "$PLIST" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string thunderbird" "$PLIST" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :CFBundleIconFile thunderbird" "$PLIST"
fi
codesign --force --deep -s - "$WORK_APP" >/dev/null 2>&1 || true

rm -rf "$LAUNCHER_APP"
cp -R -X "$WORK_APP" "$LAUNCHER_APP"
rm -rf "$WORK_DIR"

# Strip quarantine attributes from the copied app and the generated launcher
/usr/bin/xattr -dr com.apple.quarantine "$APP_DEST" 2>/dev/null || true
/usr/bin/xattr -dr com.apple.quarantine "$LAUNCHER_APP" 2>/dev/null || true

# Copy the helper scripts into the bundle so they run without the repo
cp "$SCRIPT_DIR/repair_paths.py" "$TARGET_DIR/repair_paths.py"
cp "$SCRIPT_DIR/move_backup.py" "$TARGET_DIR/move_backup.py"
cp "$SCRIPT_DIR/rsync-mailbox.sh" "$TARGET_DIR/rsync-mailbox.sh"
chmod +x "$TARGET_DIR/rsync-mailbox.sh"
cp "$SCRIPT_DIR/bundle-README.txt" "$TARGET_DIR/README.txt"

echo ""
echo "Done! Your self-healing portable setup is ready at:"
echo "  $TARGET_DIR"
echo ""
echo "Folder layout created:"
echo "  $TARGET_DIR/Launch Thunderbird.app"
echo "  $TARGET_DIR/Thunderbird.app"
echo "  $TARGET_DIR/Profile/"
echo "  $TARGET_DIR/repair_paths.py"
echo "  $TARGET_DIR/move_backup.py"
echo "  $TARGET_DIR/rsync-mailbox.sh"
echo "  $TARGET_DIR/README.txt"
