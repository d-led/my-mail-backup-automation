#Requires -Version 5.1
param(
    [Parameter(Position = 0)]
    [string]$TargetDir
)

$ErrorActionPreference = 'Stop'
$ScriptName = $MyInvocation.MyCommand.Name

function Show-Usage {
    Write-Output "Usage: $ScriptName <path to target folder>"
    Write-Output "   or: MAIL_BACKUP_DIR=<path to target folder> $ScriptName"
    Write-Output "Example: $ScriptName 'D:\MailBackup\ThunderbirdPortable'"
}

function Write-TextFile([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Find-ThunderbirdInstall {
    @('C:\Program Files\Mozilla Thunderbird', 'C:\Program Files (x86)\Mozilla Thunderbird') |
        Where-Object { [System.IO.File]::Exists([System.IO.Path]::Combine($_, 'thunderbird.exe')) } |
        Select-Object -First 1
}

if (-not $TargetDir) {
    if ($env:MAIL_BACKUP_DIR) {
        $TargetDir = $env:MAIL_BACKUP_DIR
    } else {
        Show-Usage
        exit 1
    }
}

New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
$TargetDir = (Resolve-Path -LiteralPath $TargetDir).Path
$AppDest = Join-Path $TargetDir 'Thunderbird'
$ProfileDir = Join-Path $TargetDir 'Profile'
$LauncherCmd = Join-Path $TargetDir 'Launch Thunderbird.cmd'
$LauncherPs1 = Join-Path $TargetDir 'launcher.ps1'

Write-Output "Setting up portable Thunderbird in: $TargetDir"

# 1. Copy Thunderbird into the target folder, installing it first if missing
if (-not (Test-Path -LiteralPath $AppDest)) {
    $install = Find-ThunderbirdInstall
    if (-not $install) {
        & (Join-Path $PSScriptRoot 'install_thunderbird.ps1')
        $install = Find-ThunderbirdInstall
    }
    if (-not $install) {
        throw "Thunderbird installation not found. Install Thunderbird and re-run."
    }
    Write-Output "Copying Thunderbird from $install..."
    Copy-Item -LiteralPath $install -Destination $AppDest -Recurse
} else {
    Write-Output 'Thunderbird already exists in target folder.'
}

# 2. Create the Profile folder and pre-seed portable defaults
New-Item -ItemType Directory -Force -Path $ProfileDir | Out-Null
$UserJs = Join-Path $ProfileDir 'user.js'

if (-not (Test-Path -LiteralPath $UserJs)) {
    Write-Output 'Creating user.js with Maildir & multi-account OAuth defaults...'
    Write-TextFile $UserJs @'
// Store every email as an individual file (Maildir) for safer backups
user_pref("mail.serverDefaultStoreContractID", "@mozilla.org/msgstore/maildirstore;1");

// Isolate OAuth login popups so multiple Gmail/Hotmail/Yahoo accounts don't collide
user_pref("mailnews.oauth.usePrivateBrowser", true);

// Disable default mail client prompts on host machines
user_pref("mail.shell.checkDefaultClient", false);
'@
}

# 3. Write the relative-path launcher with path sanitizer and config snapshots
Write-Output "Creating relative-path launcher with auto-healing: $LauncherCmd"

Write-TextFile $LauncherPs1 @'
$ErrorActionPreference = 'Stop'

$BaseDir = $PSScriptRoot
$TbExe = Join-Path $BaseDir 'Thunderbird\thunderbird.exe'
$ProfilePath = Join-Path $BaseDir 'Profile'
$BackupRoot = Join-Path $BaseDir 'Profile_Config_Backups'
$PrefsFile = Join-Path $ProfilePath 'prefs.js'

function Show-Alert([string]$Title, [string]$Message) {
    Add-Type -AssemblyName PresentationFramework
    [System.Windows.MessageBox]::Show($Message, $Title, 'OK', 'Warning') | Out-Null
}

if (-not (Test-Path -LiteralPath $TbExe)) {
    Show-Alert 'Thunderbird Not Found' 'Ensure thunderbird.exe is in the Thunderbird folder next to this launcher.'
    exit 1
}

New-Item -ItemType Directory -Force -Path $ProfilePath | Out-Null

# Bring the running instance to front instead of starting a second one
$running = Get-CimInstance Win32_Process -Filter "Name = 'thunderbird.exe'" |
    Where-Object { $_.CommandLine -and $_.CommandLine -like "*$ProfilePath*" } |
    Select-Object -First 1
if ($running) {
    $shell = New-Object -ComObject WScript.Shell
    [void]$shell.AppActivate([int]$running.ProcessId)
    exit 0
}

# Step A: Snapshot critical config and OAuth credential files (keep last 5)
if (Test-Path -LiteralPath $PrefsFile) {
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $snapDir = Join-Path $BackupRoot $stamp
    New-Item -ItemType Directory -Force -Path $snapDir | Out-Null
    foreach ($name in 'prefs.js', 'user.js', 'logins.json', 'key4.db', 'cert9.db', 'pkcs11.txt') {
        $file = Join-Path $ProfilePath $name
        if (Test-Path -LiteralPath $file) { Copy-Item -LiteralPath $file -Destination $snapDir }
    }
    Get-ChildItem -LiteralPath $BackupRoot -Directory |
        Sort-Object Name -Descending | Select-Object -Skip 5 |
        Remove-Item -Recurse -Force
}

# Step B: Strip stale absolute directory paths in prefs.js so [ProfD] relative paths take over
if (Test-Path -LiteralPath $PrefsFile) {
    $profile = (Resolve-Path -LiteralPath $ProfilePath).Path
    $pattern = '^user_pref\("mail\.(?:server\.server\d+|root)\.directory",\s*"([^"]+)"\);'
    $changed = $false
    $lines = foreach ($line in [System.IO.File]::ReadAllLines($PrefsFile)) {
        if ($line -match $pattern) {
            $saved = $Matches[1].Replace('\\', '\')
            if (-not $saved.StartsWith($profile, [System.StringComparison]::OrdinalIgnoreCase)) {
                $changed = $true
                continue
            }
        }
        $line
    }
    if ($changed) {
        [System.IO.File]::WriteAllLines($PrefsFile, [string[]]$lines, (New-Object System.Text.UTF8Encoding($false)))
    }
}

# Step C: Launch Thunderbird detached with the portable profile
Start-Process -FilePath $TbExe -ArgumentList '-profile', "`"$ProfilePath`""
'@

Write-TextFile $LauncherCmd "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0launcher.ps1`"`r`nexit /b %ERRORLEVEL%`r`n"

# Copy the helper scripts into the bundle so they run without the repo
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'repair_paths.py') -Destination $TargetDir -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'move_backup.py') -Destination $TargetDir -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'rsync-mailbox.ps1') -Destination $TargetDir -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'bundle-README.txt') -Destination (Join-Path $TargetDir 'README.txt') -Force

Write-Output ''
Write-Output 'Done! Your self-healing portable setup is ready at:'
Write-Output "  $TargetDir"
Write-Output ''
Write-Output 'Folder layout created:'
Write-Output "  $LauncherCmd"
Write-Output "  $LauncherPs1"
Write-Output "  $AppDest"
Write-Output "  $ProfileDir"
Write-Output "  $(Join-Path $TargetDir 'repair_paths.py')"
Write-Output "  $(Join-Path $TargetDir 'move_backup.py')"
Write-Output "  $(Join-Path $TargetDir 'rsync-mailbox.ps1')"
Write-Output "  $(Join-Path $TargetDir 'README.txt')"
