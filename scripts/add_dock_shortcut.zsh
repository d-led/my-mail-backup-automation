#!/bin/zsh
set -euo pipefail

PROG="$0"

usage() {
  echo "Usage: $PROG /path/to/ThunderbirdPortable"
  echo "   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable $PROG"
  echo "Example: $PROG /Volumes/MySSD/ThunderbirdPortable"
}

if [[ $# -lt 1 ]]; then
  if [[ -n "${MAIL_BACKUP_DIR:-}" ]]; then
    set -- "$MAIL_BACKUP_DIR"
  else
    usage
    exit 1
  fi
fi

BUNDLE="$(cd "$1" && pwd)"
LAUNCHER="$BUNDLE/Launch Thunderbird.app"

if [[ ! -d "$LAUNCHER" ]]; then
  echo "Error: $LAUNCHER not found. Run setup_portable_thunderbird.zsh first."
  exit 1
fi

launcher_in_dock() {
  defaults export com.apple.dock - | /usr/bin/python3 -c '
import plistlib, sys, urllib.parse

target = sys.argv[1].rstrip("/")
dock = plistlib.loads(sys.stdin.buffer.read())
for entry in dock.get("persistent-apps", []):
    url = entry.get("tile-data", {}).get("file-data", {}).get("_CFURLString", "")
    path = urllib.parse.unquote(url.removeprefix("file://")).rstrip("/")
    if path == target:
        sys.exit(0)
sys.exit(1)
' "$LAUNCHER"
}

if launcher_in_dock; then
  echo "Already in Dock: $LAUNCHER"
  exit 0
fi

defaults write com.apple.dock persistent-apps -array-add \
  "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>$LAUNCHER</string><key>_CFURLStringType</key><integer>0</integer></dict></dict></dict>"

echo "Added to Dock: $LAUNCHER"
echo "Restart the Dock to show it: killall Dock"
