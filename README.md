# Mail backup — portable Thunderbird setup

A self-contained mail backup: portable Thunderbird on an external drive, with
double-clickable launchers and incremental backups, on macOS and Windows.

## Requirements

- macOS (`osascript`, `xattr`, `/usr/bin/python3`) or Windows (PowerShell 5.1+)
- An external drive or folder for the bundle, e.g. `/Volumes/MySSD/ThunderbirdPortable`

Thunderbird is used from `/Applications/Thunderbird.app` on macOS and from
`C:\Program Files\Mozilla Thunderbird` (or `C:\Program Files (x86)\Mozilla
Thunderbird`) on Windows. Setup installs it when missing: Homebrew cask or the
official download on macOS, Chocolatey or the official installer on Windows.

## Quick start

Pre-set `MAIL_BACKUP_DIR` and `MAIL_BACKUP_SEED` (recommended for hassle-free
setup), then run one command.

macOS:

```zsh
export MAIL_BACKUP_DIR="/Volumes/MySSD/ThunderbirdPortable"
export MAIL_BACKUP_SEED="you@gmail.com,other@hotmail.com,third@yahoo.com"

scripts/full-setup.zsh
```

Windows:

```powershell
$env:MAIL_BACKUP_DIR = 'D:\MailBackup\ThunderbirdPortable'
$env:MAIL_BACKUP_SEED = 'you@gmail.com,other@hotmail.com,third@yahoo.com'

powershell -File scripts\full-setup.ps1
```

`full-setup` runs the sub-scripts in order: creates the bundle, seeds the
accounts (when `MAIL_BACKUP_SEED` is set and `Profile/prefs.js` does not exist
yet), builds the backup app and adds the launcher shortcut. Then open
`Launch Thunderbird` and complete the OAuth sign-in prompts.

## Scripts

- `full-setup.zsh` / `full-setup.ps1` — run the four setup scripts below in order
- `install_thunderbird.zsh` / `install_thunderbird.ps1` — install Thunderbird
  when missing (Homebrew cask or official download from thunderbird.net;
  Chocolatey or official installer on Windows); called by setup
- `setup_portable_thunderbird.*` — copy Thunderbird (installing it first if
  missing), create `Profile/` with `user.js`, build `Launch Thunderbird`
  (snapshots, path stripping, focuses an already-running instance), copy the
  helper scripts below into the bundle
- `seed_accounts.py` — write `Profile/prefs.js` from `MAIL_BACKUP_SEED`
  (`full-setup` skips it when `prefs.js` already exists)
- `create_backup_app.*` — build `Backup Thunderbird` (folder picker + additive copy)
- `rsync-mailbox.sh` / `rsync-mailbox.ps1` — backup from the terminal without the folder picker
  (also copied into the bundle by setup; there the source defaults to the bundle)
- `repair_paths.py` — rewrite absolute paths in `prefs.js` after the drive moved
  (also copied into the bundle by setup)
- `move_backup.py` — copy the bundle to another drive, fix its paths and
  repoint the launcher shortcut (also copied into the bundle by setup)
- `bundle-README.txt` — terse "what to do when" guide, copied into the bundle as `README.txt`
- `add_dock_shortcut.zsh` / `add_shortcut.ps1` — launcher shortcut in the Dock (macOS) or Desktop/Start Menu (Windows)

## MAIL_BACKUP_DIR

`MAIL_BACKUP_DIR` is the portable bundle folder. When exported, the bundle path
can be left out of every command:

```zsh
export MAIL_BACKUP_DIR="/Volumes/MySSD/ThunderbirdPortable"

scripts/full-setup.zsh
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

## Windows

The PowerShell scripts mirror the macOS ones (`MAIL_BACKUP_DIR` and
`MAIL_BACKUP_SEED` work the same): `full-setup.ps1` runs
`setup_portable_thunderbird.ps1`, `seed_accounts.py`, `create_backup_app.ps1`
and `add_shortcut.ps1` in order.

Differences from macOS:

- Thunderbird is copied from `C:\Program Files\Mozilla Thunderbird` (or the
  x86 folder) into `Thunderbird\`; the launcher is `Launch Thunderbird.cmd`
  plus `launcher.ps1` instead of an `.app` bundle, with the same snapshots,
  path stripping and focus-if-running behaviour.
- Backups use `robocopy /E` into `<chosen folder>\<BundleName>_Backup` from
  `Backup Thunderbird.cmd` / `Backup Thunderbird.lnk`; robocopy runs without
  `/MIR` or `/PURGE`, so the backup never deletes.
- `add_shortcut.ps1` creates `Launch Thunderbird.lnk` on the Desktop
  (`-StartMenu` puts it in the Start Menu programs folder); Windows does not
  let a script pin to the taskbar.
- `seed_accounts.py` and `repair_paths.py` are the same Python scripts on both
  platforms; `repair_paths.py` handles backslash paths and `prefs.js` escaping.

The PowerShell scripts parse-check on PowerShell but have not been executed on
a Windows machine yet.

## 1. Create the portable bundle

```zsh
scripts/setup_portable_thunderbird.zsh "/Volumes/MySSD/ThunderbirdPortable"
```

Side by side in the chosen folder:

- `Thunderbird.app` — copied from `/Applications` (installed first if missing)
- `Profile/` — pre-seeded `user.js` (Maildir storage, private OAuth windows, no default-client prompt)
- `Launch Thunderbird.app` — double-clickable launcher
- `repair_paths.py`, `move_backup.py`, `rsync-mailbox.sh`, `README.txt` — helper scripts and guide that run without the repo

The launcher resolves paths relative to its own location; renaming the drive or
moving the folder needs no edits. On launch it:

1. snapshots `prefs.js`, `user.js`, `logins.json`, `key4.db`, `cert9.db`, `pkcs11.txt` into `Profile_Config_Backups/`, keeping the last 5
2. strips stale absolute `*.directory` paths from `prefs.js` so Thunderbird falls back to the relative `[ProfD]` paths
3. brings the running instance to the front instead of starting a second one

## 2. Seed accounts

Edit the `ACCOUNTS` list at the top of `scripts/seed_accounts.py`, or point
`MAIL_BACKUP_SEED` at a JSON file (see above):

```zsh
scripts/seed_accounts.py "/Volumes/MySSD/ThunderbirdPortable/Profile"
```

Writes `Profile/prefs.js` with IMAP (OAuth2, Maildir, full offline sync, a
5-minute check interval),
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

Run from inside the bundle, the source defaults to the bundle:

```zsh
/Volumes/MySSD/ThunderbirdPortable/rsync-mailbox.sh "/Volumes/BackupDrive/ThunderbirdPortable_Backup"
```

## Launcher permission (macOS)

`Launch Thunderbird.app` and `Backup Thunderbird.app` are AppleScript applets.
The first time each is started from the Dock or Finder, macOS asks:

> "Launch Thunderbird" would like to access files on a removable volume. → **Allow**

That grants access to the app only. Do **not** grant Full Disk Access to
`/bin/zsh` — a zsh script app is auto-denied on removable volumes, which is why
the launchers are applets. If a launch does nothing and no prompt appears,
check System Settings → Privacy & Security → Files and Folders for the app (or
remove its entry there and launch again to get the prompt back).

## Repair paths after moving the drive

If the drive is renamed or mounted at a different path and an inbox fails to
load:

```zsh
scripts/repair_paths.py "/Volumes/NewName/ThunderbirdPortable/Profile"
```

Rewrites absolute `*.directory` entries in `prefs.js` to the profile's current
location, backs up `prefs.js` first, and clears `folderCache.json` and
`panacea.dat`. The launcher strips stale absolute paths on every start.

Setup also copies `repair_paths.py` into the bundle, so the repo is not needed
on the machine using the drive:

```zsh
python3 "/Volumes/NewName/ThunderbirdPortable/repair_paths.py"
```

Run without an argument it uses the `Profile/` folder next to it.

## Move to another drive

Quit Thunderbird, then run the move script from inside the current bundle:

```zsh
python3 "/Volumes/MySSD/ThunderbirdPortable/move_backup.py" "/Volumes/NewDrive/ThunderbirdPortable"
```

It checks that Thunderbird is closed and that the destination is empty and has
enough free space, copies the bundle (the source is left untouched), repairs
the paths in the copied `prefs.js`, and repoints the `~/Applications` link and
the Dock entry at the new location. Then set `MAIL_BACKUP_DIR` to the new path,
open `Launch Thunderbird`, and delete the old bundle when satisfied.

## Spotlight indexing

A mail archive does not need Spotlight; the index costs space and rebuilds on
exFAT/HDD. Turn indexing off for the drive's volume:

```zsh
sudo mdutil -i off /Volumes/MySSD
```

## Moving between Macs

Thunderbird can cache absolute paths in `Profile/prefs.js`
(`mail.server.serverN.directory`). The relative `directory-rel` pref
(`[ProfD]...`) sits next to it; the launcher and `repair_paths.py` make
Thunderbird fall back to it.

The backup is a runnable clone: apps keep their permissions and quarantine
flags are cleared, so the backup drive can be used directly for recovery.
