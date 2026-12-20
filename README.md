# Portable Thunderbird for macOS — setup & backup

A self-contained, portable Thunderbird setup on an external drive, with
double-clickable launchers and incremental backups.

## Requirements

- macOS (`osascript`, `xattr`, `/usr/bin/python3`)
- Thunderbird installed in `/Applications/Thunderbird.app`
- An external drive or folder for the bundle, e.g. `/Volumes/MySSD/ThunderbirdPortable`

## MAIL_BACKUP_DIR

`MAIL_BACKUP_DIR` is the portable bundle folder. When exported, the bundle path
can be left out of every command:

```zsh
export MAIL_BACKUP_DIR="/Volumes/MySSD/ThunderbirdPortable"

scripts/setup_portable_thunderbird.zsh
scripts/seed_accounts.py
scripts/create_backup_app.zsh
scripts/rsync-mailbox.sh "/Volumes/BackupDrive/ThunderbirdPortable_Backup"
scripts/repair_paths.py
scripts/add_dock_shortcut.zsh
```

`seed_accounts.py` and `repair_paths.py` use `$MAIL_BACKUP_DIR/Profile` when
no profile path is given. An explicit path argument overrides the variable.

## MAIL_BACKUP_SEED

`MAIL_BACKUP_SEED` sets the accounts for `seed_accounts.py` and overrides the
built-in `ACCOUNTS` list. It takes a comma-separated list of email addresses:

```zsh
export MAIL_BACKUP_SEED="you@gmail.com,other@hotmail.com,third@yahoo.com"
```

The provider comes from the domain:

- `gmail.com`, `googlemail.com` → gmail
- `hotmail.com`, `hotmail.co.uk`, `outlook.com`, `live.com`, `msn.com` → hotmail
- `yahoo.com`, `yahoo.co.uk`, `ymail.com`, `rocketmail.com` → yahoo

The display name is the part before `@`. For other domains, pass a JSON file
path or inline JSON with explicit entries:

```json
[
  {"email": "you@example.org", "name": "Personal", "provider": "gmail"}
]
```

```zsh
MAIL_BACKUP_SEED=accounts.json scripts/seed_accounts.py
```

## 1. Create the portable bundle

```zsh
scripts/setup_portable_thunderbird.zsh "/Volumes/MySSD/ThunderbirdPortable"
```

Side by side in the chosen folder:

- `Thunderbird.app` — copied from `/Applications`
- `Profile/` — pre-seeded `user.js` (Maildir storage, private OAuth windows, no default-client prompt)
- `Launch Thunderbird.app` — double-clickable launcher

The launcher resolves paths relative to its own location; renaming the drive or
moving the folder needs no edits. On launch it:

1. snapshots `prefs.js`, `user.js`, `logins.json`, `key4.db`, `cert9.db`, `pkcs11.txt` into `Profile_Config_Backups/`, keeping the last 5
2. strips stale absolute `*.directory` paths from `prefs.js` so Thunderbird falls back to the relative `[ProfD]` paths
3. refuses to start a second instance against the same profile

## 2. Seed accounts

Edit the `ACCOUNTS` list at the top of `scripts/seed_accounts.py`, or point
`MAIL_BACKUP_SEED` at a JSON file (see above):

```zsh
scripts/seed_accounts.py "/Volumes/MySSD/ThunderbirdPortable/Profile"
```

Writes `Profile/prefs.js` with IMAP (OAuth2, Maildir, full offline sync),
SMTP, identities and Sent/Drafts/Archive mappings for Gmail, Hotmail/Outlook
and Yahoo. It overwrites `prefs.js`, so run it before the first launch, then
open `Launch Thunderbird.app` and complete the OAuth sign-in prompts.

Server hosts and ports match Thunderbird's provider autoconfig:
`imap.gmail.com`/`smtp.gmail.com` (993/465, SSL),
`outlook.office365.com`/`smtp-mail.outlook.com` (993/587, SSL/STARTTLS),
`imap.mail.yahoo.com`/`smtp.mail.yahoo.com` (993/465, SSL).

Backups never delete anything locally: rsync runs without `--delete`, so mail
that a provider removes from the server stays in the profile copy on the backup
drive. The seed sets `delete_model` to 1 (move to trash) and turns off
expunge-inbox-on-exit and empty-trash-on-exit.

## 3. Add the backup app

```zsh
scripts/create_backup_app.zsh "/Volumes/MySSD/ThunderbirdPortable"
```

Adds `Backup Thunderbird.app` to the bundle. Double-clicking it opens a
Finder folder picker and copies the whole bundle incrementally into
`<chosen folder>/<BundleName>_Backup`. Nothing in the backup is deleted: mail
removed from the source (for example deleted on the server) stays in the
backup. Locks and caches (`cache2`, `startupCache`, `shader-cache`, `crashes`,
`minidumps`, lock files) are excluded.

## Dock shortcut

```zsh
scripts/add_dock_shortcut.zsh "/Volumes/MySSD/ThunderbirdPortable"
```

Adds `Launch Thunderbird.app` to the Dock; does nothing if it is already
listed. Restart the Dock (`killall Dock`) to show it.

## Backup from the terminal

```zsh
scripts/rsync-mailbox.sh "/Volumes/MySSD/ThunderbirdPortable" "/Volumes/BackupDrive/ThunderbirdPortable_Backup"
```

Incremental copy of the whole bundle without the folder picker. Files removed
from the source stay in the backup; both backups refuse to run while
Thunderbird is open against that profile.

## Repair paths after moving the drive

If the drive is renamed or mounted at a different path and an inbox fails to
load:

```zsh
scripts/repair_paths.py "/Volumes/NewName/ThunderbirdPortable/Profile"
```

Rewrites absolute `*.directory` entries in `prefs.js` to the profile's current
location, backs up `prefs.js` first, and clears `folderCache.json` and
`panacea.dat`. The launcher strips stale absolute paths on every start.

## Moving between Macs

Thunderbird can cache absolute paths in `Profile/prefs.js`
(`mail.server.serverN.directory`). The relative `directory-rel` pref
(`[ProfD]...`) sits next to it; the launcher and `repair_paths.py` make
Thunderbird fall back to it.

The backup is a runnable clone: apps keep their permissions and quarantine
flags are cleared, so the backup drive can be used directly for recovery.
