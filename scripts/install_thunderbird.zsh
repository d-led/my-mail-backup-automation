#!/bin/zsh
set -euo pipefail

APP="/Applications/Thunderbird.app"

if [[ -d "$APP" ]]; then
  echo "Thunderbird already installed at $APP"
  exit 0
fi

if command -v brew >/dev/null 2>&1; then
  echo "Installing Thunderbird via Homebrew..."
  brew install --cask thunderbird
  if [[ -d "$APP" ]]; then
    echo "Installed: $APP"
    exit 0
  fi
fi

if [[ ! -w /Applications ]]; then
  echo "Error: /Applications is not writable. Install Thunderbird from https://www.thunderbird.net/en-GB/thunderbird/all/"
  exit 1
fi

echo "Downloading Thunderbird from thunderbird.net..."
WORK="$(mktemp -d)"
MOUNT=""
cleanup() {
  [[ -n "$MOUNT" ]] && hdiutil detach "$MOUNT" >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

curl -fL --retry 3 -o "$WORK/thunderbird.dmg" \
  "https://download.mozilla.org/?product=thunderbird-latest-ssl&os=osx&lang=en-US"
MOUNT="$WORK/mnt"
hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT" "$WORK/thunderbird.dmg" >/dev/null
cp -R "$MOUNT/Thunderbird.app" "$APP"
hdiutil detach "$MOUNT" >/dev/null
MOUNT=""
/usr/bin/xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true

echo "Installed: $APP"
