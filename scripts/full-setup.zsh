#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [[ $# -ge 1 ]]; then
  export MAIL_BACKUP_DIR="$1"
fi

if [[ -z "${MAIL_BACKUP_DIR:-}" ]]; then
  echo "Usage: $0 [path to ThunderbirdPortable]"
  echo "   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable $0"
  echo "Example: $0 /Volumes/MySSD/ThunderbirdPortable"
  exit 1
fi

"$SCRIPT_DIR/setup_portable_thunderbird.zsh" "$MAIL_BACKUP_DIR"

if [[ -f "$MAIL_BACKUP_DIR/Profile/prefs.js" ]]; then
  echo "Profile already initialised; skipping account seeding."
elif [[ -n "${MAIL_BACKUP_SEED:-}" ]]; then
  python3 "$SCRIPT_DIR/seed_accounts.py" "$MAIL_BACKUP_DIR/Profile"
else
  echo "MAIL_BACKUP_SEED is not set; skipping account seeding."
fi

"$SCRIPT_DIR/create_backup_app.zsh" "$MAIL_BACKUP_DIR"
"$SCRIPT_DIR/add_dock_shortcut.zsh" "$MAIL_BACKUP_DIR"

echo ""
echo "Full setup complete. Open Launch Thunderbird and complete the OAuth sign-in prompts."
