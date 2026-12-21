#!/usr/bin/env python3
"""
Pre-seeds a portable Thunderbird Profile with Gmail, Hotmail/Outlook.com,
and Yahoo accounts configured for OAuth2, Maildir, full offline download,
and relative [ProfD] paths.

Usage:
  python3 seed_accounts.py /Volumes/MySSD/ThunderbirdPortable/Profile
  MAIL_BACKUP_DIR=/Volumes/MySSD/ThunderbirdPortable python3 seed_accounts.py
  MAIL_BACKUP_SEED=me@gmail.com,other@hotmail.com python3 seed_accounts.py

MAIL_BACKUP_SEED overrides ACCOUNTS below. It takes a comma-separated list of
email addresses (provider inferred from the domain), a JSON file path, or the
JSON list itself of {"email", "name", "provider"} entries.
"""

import json
import os
import sys
import pathlib

# =====================================================================
# 1. EDIT YOUR ACCOUNTS HERE (provider: "gmail", "hotmail", or "yahoo")
# =====================================================================
ACCOUNTS = [
    {"email": "you1@gmail.com",      "name": "Personal Gmail", "provider": "gmail"},
    {"email": "you2@gmail.com",      "name": "Work Gmail",     "provider": "gmail"},
    {"email": "you1@hotmail.com",    "name": "Hotmail Main",   "provider": "hotmail"},
    {"email": "you1@outlook.com",    "name": "Outlook Alt",    "provider": "hotmail"},
    {"email": "you1@yahoo.com",      "name": "Yahoo Main",     "provider": "yahoo"},
]

# How often Thunderbird checks the servers for new mail (minutes; default is 10)
CHECK_INTERVAL_MINUTES = 5

# Provider server templates (IMAP + SMTP with OAuth2 = authMethod 10)
PROVIDERS = {
    "gmail": {
        "imap_host": "imap.gmail.com",
        "imap_port": 993,
        "smtp_host": "smtp.gmail.com",
        "smtp_port": 465,
        "smtp_socket": 3,   # 3 = SSL/TLS
        "auth": 10,         # 10 = OAuth2
        "sent_folder": "[Gmail]/Sent Mail",
        "drafts_folder": "[Gmail]/Drafts",
        "trash_folder": "[Gmail]/Trash",
        "archive_folder": "[Gmail]/All Mail",
        "delete_model": 1,  # 1 = move to trash, 0 = mark deleted, 2 = remove immediately
    },
    "hotmail": {
        "imap_host": "outlook.office365.com",
        "imap_port": 993,
        "smtp_host": "smtp-mail.outlook.com",
        "smtp_port": 587,
        "smtp_socket": 2,   # 2 = STARTTLS
        "auth": 10,         # 10 = OAuth2
        "sent_folder": "Sent",
        "drafts_folder": "Drafts",
        "trash_folder": "Deleted",
        "archive_folder": "Archive",
        "delete_model": 1,
    },
    "yahoo": {
        "imap_host": "imap.mail.yahoo.com",
        "imap_port": 993,
        "smtp_host": "smtp.mail.yahoo.com",
        "smtp_port": 465,
        "smtp_socket": 3,   # 3 = SSL/TLS
        "auth": 10,         # 10 = OAuth2
        "sent_folder": "Sent",
        "drafts_folder": "Draft",
        "trash_folder": "Trash",
        "archive_folder": "Archive",
        "delete_model": 1,
    },
}


PROVIDER_BY_DOMAIN = {
    "gmail.com": "gmail",
    "googlemail.com": "gmail",
    "hotmail.com": "hotmail",
    "hotmail.co.uk": "hotmail",
    "outlook.com": "hotmail",
    "live.com": "hotmail",
    "msn.com": "hotmail",
    "yahoo.com": "yahoo",
    "yahoo.co.uk": "yahoo",
    "ymail.com": "yahoo",
    "rocketmail.com": "yahoo",
}


def accounts_from_json(raw, source):
    try:
        accounts = json.loads(raw)
    except json.JSONDecodeError as error:
        raise SystemExit(f"Error: {source} is not valid JSON: {error}")

    if not isinstance(accounts, list) or not accounts:
        raise SystemExit(f"Error: {source} must be a non-empty JSON list of accounts")

    for index, account in enumerate(accounts, start=1):
        if not isinstance(account, dict):
            raise SystemExit(f"Error: {source} account #{index} is not a JSON object")
        missing = [key for key in ("email", "name", "provider") if key not in account]
        if missing:
            raise SystemExit(f"Error: {source} account #{index} is missing: {', '.join(missing)}")

    return accounts


def accounts_from_email_list(value):
    accounts = []
    for email in (part.strip() for part in value.split(",")):
        if not email:
            continue
        local_part, _, domain = email.rpartition("@")
        if not local_part or not domain:
            raise SystemExit(f"Error: not an email address in MAIL_BACKUP_SEED: {email}")
        provider = PROVIDER_BY_DOMAIN.get(domain.lower())
        if provider is None:
            raise SystemExit(
                f"Error: no provider known for {email}; use JSON entries with an explicit \"provider\""
            )
        accounts.append({"email": email, "name": local_part, "provider": provider})

    if not accounts:
        raise SystemExit("Error: MAIL_BACKUP_SEED contains no email addresses")
    return accounts


def load_accounts():
    seed = os.environ.get("MAIL_BACKUP_SEED")
    if not seed:
        return ACCOUNTS

    if seed.lstrip().startswith("["):
        return accounts_from_json(seed, "MAIL_BACKUP_SEED")
    if "@" in seed:
        return accounts_from_email_list(seed)

    seed_path = pathlib.Path(seed).expanduser()
    if not seed_path.is_file():
        raise SystemExit(f"Error: MAIL_BACKUP_SEED file not found: {seed_path}")
    return accounts_from_json(seed_path.read_text(encoding="utf-8"), str(seed_path))


def build_prefs(profile_dir: pathlib.Path, accounts):
    profile_dir.mkdir(parents=True, exist_ok=True)
    imap_root = profile_dir / "ImapMail"
    local_root = profile_dir / "Mail" / "Local Folders"
    imap_root.mkdir(parents=True, exist_ok=True)
    local_root.mkdir(parents=True, exist_ok=True)

    lines = [
        "// Auto-generated portable multi-account seed",
        'user_pref("mail.serverDefaultStoreContractID", "@mozilla.org/msgstore/maildirstore;1");',
        'user_pref("mailnews.oauth.usePrivateBrowser", true);',
        'user_pref("mail.shell.checkDefaultClient", false);',
        'user_pref("mail.accountmanager.localfoldersserver", "server99");',
        'user_pref("mail.server.server99.type", "none");',
        'user_pref("mail.server.server99.hostname", "Local Folders");',
        'user_pref("mail.server.server99.name", "Local Folders");',
        'user_pref("mail.server.server99.directory-rel", "[ProfD]Mail/Local Folders");',
        'user_pref("mail.server.server99.storeContractID", "@mozilla.org/msgstore/maildirstore;1");',
    ]

    account_ids = []
    smtp_ids = []

    for idx, acct in enumerate(accounts, start=1):
        email = acct["email"].strip()
        full_name = acct["name"].strip()
        pkey = acct["provider"].strip().lower()
        if pkey not in PROVIDERS:
            raise SystemExit(f"Error: unsupported provider '{pkey}' for {email}")

        p = PROVIDERS[pkey]
        srv_id = f"server{idx}"
        id_id = f"id{idx}"
        acct_id = f"account{idx}"
        smtp_id = f"smtp{idx}"

        # Create distinct folder name per account under ImapMail
        folder_name = f"{p['imap_host']}-{idx}" if idx > 1 else p["imap_host"]
        (imap_root / folder_name).mkdir(parents=True, exist_ok=True)

        encoded_email = email.replace("@", "%40")
        base_uri = f"imap://{encoded_email}@{p['imap_host']}"

        # Incoming IMAP server (relative [ProfD] path + Maildir + full offline sync)
        lines.extend([
            f'user_pref("mail.server.{srv_id}.type", "imap");',
            f'user_pref("mail.server.{srv_id}.hostname", "{p["imap_host"]}");',
            f'user_pref("mail.server.{srv_id}.port", {p["imap_port"]});',
            f'user_pref("mail.server.{srv_id}.socketType", 3);',
            f'user_pref("mail.server.{srv_id}.authMethod", {p["auth"]});',
            f'user_pref("mail.server.{srv_id}.userName", "{email}");',
            f'user_pref("mail.server.{srv_id}.name", "{email}");',
            f'user_pref("mail.server.{srv_id}.directory-rel", "[ProfD]ImapMail/{folder_name}");',
            f'user_pref("mail.server.{srv_id}.storeContractID", "@mozilla.org/msgstore/maildirstore;1");',
            f'user_pref("mail.server.{srv_id}.offline_download", true);',
            f'user_pref("mail.server.{srv_id}.autosync_offline_stores", true);',
            f'user_pref("mail.server.{srv_id}.check_time", {CHECK_INTERVAL_MINUTES});',
            f'user_pref("mail.server.{srv_id}.max_cached_connections", 3);',
            f'user_pref("mail.server.{srv_id}.delete_model", {p["delete_model"]});',
            f'user_pref("mail.server.{srv_id}.trash_folder_name", "{p["trash_folder"]}");',
            # Nothing is expunged or emptied on exit, and sync never deletes on the server
            f'user_pref("mail.server.{srv_id}.cleanup_inbox_on_exit", false);',
            f'user_pref("mail.server.{srv_id}.empty_trash_on_exit", false);',
        ])

        # Outgoing SMTP server
        lines.extend([
            f'user_pref("mail.smtpserver.{smtp_id}.hostname", "{p["smtp_host"]}");',
            f'user_pref("mail.smtpserver.{smtp_id}.port", {p["smtp_port"]});',
            f'user_pref("mail.smtpserver.{smtp_id}.try_ssl", {p["smtp_socket"]});',
            f'user_pref("mail.smtpserver.{smtp_id}.authMethod", {p["auth"]});',
            f'user_pref("mail.smtpserver.{smtp_id}.username", "{email}");',
            f'user_pref("mail.smtpserver.{smtp_id}.description", "{email}");',
        ])

        # Identity + Special Folder Mappings (Sent, Drafts, Archive)
        lines.extend([
            f'user_pref("mail.identity.{id_id}.fullName", "{full_name}");',
            f'user_pref("mail.identity.{id_id}.useremail", "{email}");',
            f'user_pref("mail.identity.{id_id}.smtpServer", "{smtp_id}");',
            f'user_pref("mail.identity.{id_id}.fcc_folder", "{base_uri}/{p["sent_folder"]}");',
            f'user_pref("mail.identity.{id_id}.fcc_folder_picker_mode", "1");',
            f'user_pref("mail.identity.{id_id}.draft_folder", "{base_uri}/{p["drafts_folder"]}");',
            f'user_pref("mail.identity.{id_id}.drafts_folder_picker_mode", "1");',
            f'user_pref("mail.identity.{id_id}.archive_folder", "{base_uri}/{p["archive_folder"]}");',
            f'user_pref("mail.identity.{id_id}.archives_folder_picker_mode", "1");',
        ])

        # Bind Account -> Identity + Server
        lines.extend([
            f'user_pref("mail.account.{acct_id}.identities", "{id_id}");',
            f'user_pref("mail.account.{acct_id}.server", "{srv_id}");',
        ])

        account_ids.append(acct_id)
        smtp_ids.append(smtp_id)

    # Append Local Folders account at the end
    account_ids.append("account99")
    lines.extend([
        'user_pref("mail.account.account99.server", "server99");',
        f'user_pref("mail.accountmanager.accounts", "{",".join(account_ids)}");',
        'user_pref("mail.accountmanager.defaultaccount", "account1");',
        f'user_pref("mail.smtpservers", "{",".join(smtp_ids)}");',
        'user_pref("mail.smtp.defaultserver", "smtp1");',
    ])

    prefs_path = profile_dir / "prefs.js"
    prefs_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Seeded {len(accounts)} accounts into: {prefs_path}")
    print("Next step: Double-click 'Launch Thunderbird.app' and complete the OAuth sign-in prompts.")


def profile_dir_from_args(argv):
    if len(argv) >= 2:
        return pathlib.Path(argv[1])
    backup_dir = os.environ.get("MAIL_BACKUP_DIR")
    if backup_dir:
        return pathlib.Path(backup_dir) / "Profile"
    print("Usage: python3 seed_accounts.py /path/to/ThunderbirdPortable/Profile")
    print("   or: MAIL_BACKUP_DIR=/path/to/ThunderbirdPortable python3 seed_accounts.py")
    sys.exit(1)


if __name__ == "__main__":
    build_prefs(profile_dir_from_args(sys.argv).resolve(), load_accounts())
