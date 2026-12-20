#Requires -Version 5.1
param(
    [Parameter(Position = 0)]
    [string]$TargetDir
)

$ErrorActionPreference = 'Stop'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ScriptName = $MyInvocation.MyCommand.Name

if ($TargetDir) { $env:MAIL_BACKUP_DIR = $TargetDir }

if (-not $env:MAIL_BACKUP_DIR) {
    Write-Output "Usage: $ScriptName [<path to ThunderbirdPortable>]"
    Write-Output "   or: `$env:MAIL_BACKUP_DIR = '<path to ThunderbirdPortable>'; $ScriptName"
    Write-Output "Example: $ScriptName 'D:\MailBackup\ThunderbirdPortable'"
    exit 1
}

$bundle = [System.IO.Path]::GetFullPath($env:MAIL_BACKUP_DIR)
$env:MAIL_BACKUP_DIR = $bundle

& (Join-Path $ScriptDir 'setup_portable_thunderbird.ps1') $bundle

$prefs = Join-Path $bundle 'Profile\prefs.js'
if (Test-Path -LiteralPath $prefs) {
    Write-Output 'Profile already initialised; skipping account seeding.'
} elseif ($env:MAIL_BACKUP_SEED) {
    & python (Join-Path $ScriptDir 'seed_accounts.py') (Join-Path $bundle 'Profile')
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} else {
    Write-Output 'MAIL_BACKUP_SEED is not set; skipping account seeding.'
}

& (Join-Path $ScriptDir 'create_backup_app.ps1') $bundle
& (Join-Path $ScriptDir 'add_shortcut.ps1') $bundle

Write-Output ''
Write-Output 'Full setup complete. Open Launch Thunderbird and complete the OAuth sign-in prompts.'
