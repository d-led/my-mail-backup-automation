Portable Thunderbird — what to do when

OPEN MAIL
  macOS:    double-click Launch Thunderbird.app
  Windows:  double-click Launch Thunderbird.cmd

FIRST LAUNCH / SIGN-IN PROMPTS
  Complete the OAuth window for each account. Credentials are stored in this
  Profile, not in this file.

FIRST LAUNCH PERMISSION PROMPT (MACOS)
  "Launch Thunderbird" would like to access files on a removable volume -> Allow.
  Same for "Backup Thunderbird" the first time. If no prompt appears and nothing
  happens, enable the app under System Settings -> Privacy & Security ->
  Files and Folders, or remove it there and launch again.

DRIVE RENAMED, OR INBOX WON'T LOAD
  Open Launch Thunderbird — stale absolute paths are stripped on every start.
  Or, from this folder:
    python3 repair_paths.py

MOVE THE BUNDLE TO ANOTHER DRIVE
  Quit Thunderbird, then:
    python3 move_backup.py /Volumes/NewDrive/ThunderbirdPortable
  Copies this folder, fixes the paths in the copy, updates the shortcut.
  Then set MAIL_BACKUP_DIR to the new path and remove the old copy yourself.

BACK UP TO ANOTHER DRIVE
  macOS:    double-click Backup Thunderbird.app
  Windows:  double-click Backup Thunderbird.lnk
  Or from a terminal, using this folder as the source:
    macOS:    ./rsync-mailbox.sh /Volumes/BackupDrive/ThunderbirdPortable_Backup
    Windows:  powershell -File rsync-mailbox.ps1 E:\Backup\ThunderbirdPortable_Backup
  Nothing in the backup is deleted: mail removed from the server stays in the
  backup copy.

BACKUP REFUSED / "THUNDERBIRD IS STILL OPEN"
  Quit the running Thunderbird first — databases must not be copied mid-write.

"THUNDERBIRD ALREADY RUNNING"
  Only one instance may use this Profile; clicking Launch Thunderbird again brings
  the running window to the front.

ACCOUNT SETTINGS LOST
  Rolling copies of prefs.js and credentials: Profile_Config_Backups/ (last 5).

SPOTLIGHT / INDEX ERRORS
  The archive does not need Spotlight. Turn it off for the volume:
    sudo mdutil -i off /Volumes/<volume name>

REBUILD FROM SCRATCH
  Repo: scripts/full-setup.zsh (macOS) or scripts/full-setup.ps1 (Windows).
