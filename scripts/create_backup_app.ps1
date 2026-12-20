#Requires -Version 5.1
param(
    [Parameter(Position = 0)]
    [string]$TargetDir
)

$ErrorActionPreference = 'Stop'
$ScriptName = $MyInvocation.MyCommand.Name

function Show-Usage {
    Write-Output "Usage: $ScriptName <path to ThunderbirdPortable>"
    Write-Output "   or: MAIL_BACKUP_DIR=<path to ThunderbirdPortable> $ScriptName"
    Write-Output "Example: $ScriptName 'D:\MailBackup\ThunderbirdPortable'"
}

function Write-TextFile([string]$Path, [string]$Content) {
    [System.IO.File]::WriteAllText($Path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

if (-not $TargetDir) {
    if ($env:MAIL_BACKUP_DIR) {
        $TargetDir = $env:MAIL_BACKUP_DIR
    } else {
        Show-Usage
        exit 1
    }
}

$TargetDir = (Resolve-Path -LiteralPath $TargetDir).Path
$ProfileDir = Join-Path $TargetDir 'Profile'
$TbExe = Join-Path $TargetDir 'Thunderbird\thunderbird.exe'
$BackupCmd = Join-Path $TargetDir 'Backup Thunderbird.cmd'
$BackupPs1 = Join-Path $TargetDir 'Backup Thunderbird.ps1'
$BackupLnk = Join-Path $TargetDir 'Backup Thunderbird.lnk'

if (-not (Test-Path -LiteralPath $ProfileDir)) {
    Write-Output "Error: Could not find 'Profile' inside $TargetDir"
    Write-Output 'Run setup_portable_thunderbird.ps1 on this folder first.'
    exit 1
}

Write-Output "Building double-clickable backup launcher in: $TargetDir"

Write-TextFile $BackupPs1 @'
$ErrorActionPreference = 'Stop'

$SourceBundle = $PSScriptRoot
$SourceProfile = Join-Path $SourceBundle 'Profile'

function Show-Alert([string]$Title, [string]$Message, [string]$Icon = 'Warning') {
    Add-Type -AssemblyName PresentationFramework
    [System.Windows.MessageBox]::Show($Message, $Title, 'OK', $Icon) | Out-Null
}

# 1. Verify Profile exists and is not empty
if (-not (Test-Path -LiteralPath $SourceProfile)) {
    Show-Alert 'Backup Aborted' 'Could not find a Profile folder next to Backup Thunderbird.' 'Error'
    exit 1
}
if (-not (Get-ChildItem -LiteralPath $SourceProfile -Force)) {
    Show-Alert 'Backup Aborted' 'The Profile folder next to Backup Thunderbird is empty.' 'Error'
    exit 1
}

# 2. Abort if Thunderbird is currently running against this profile
$running = Get-CimInstance Win32_Process -Filter "Name = 'thunderbird.exe'" |
    Where-Object { $_.CommandLine -and $_.CommandLine -like "*$SourceProfile*" }
if ($running) {
    Show-Alert 'Thunderbird Is Still Open' 'Please quit Thunderbird before running a backup so your mail databases are not copied mid-write.'
    exit 1
}

# 3. Ask for the destination folder
Add-Type -AssemblyName System.Windows.Forms
$dialog = New-Object System.Windows.Forms.FolderBrowserDialog
$dialog.Description = 'Select your Backup Drive or Destination Folder for the Thunderbird Portable Clone:'
if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
    exit 0
}

$destParent = $dialog.SelectedPath.TrimEnd('\')
$bundleName = Split-Path -Leaf $SourceBundle
$destMirror = Join-Path $destParent ($bundleName + '_Backup')

# Prevent backing up a folder into itself
if ($destMirror.StartsWith($SourceBundle, [System.StringComparison]::OrdinalIgnoreCase)) {
    Show-Alert 'Invalid Destination' 'You cannot back up the portable folder into itself. Please choose a different drive or folder.' 'Error'
    exit 1
}

New-Item -ItemType Directory -Force -Path $destMirror | Out-Null

# 4. Copy the bundle incrementally without deleting anything in the backup
# Mail removed from the source (e.g. deleted on the server) stays in the backup.
$excludedDirs = @('cache2', 'startupCache', 'shader-cache', 'crashes', 'minidumps') |
    ForEach-Object { Join-Path $SourceProfile $_ }
$excludedFiles = @('.parentlock', 'parent.lock', 'lock') |
    ForEach-Object { Join-Path $SourceProfile $_ }
$robocopyArgs = @($SourceBundle, $destMirror, '/E', '/R:2', '/W:2', '/NP', '/XD') + $excludedDirs + @('/XF') + $excludedFiles

& robocopy.exe @robocopyArgs | Out-Null
if ($LASTEXITCODE -ge 8) {
    Show-Alert 'Backup Failed' 'An error occurred while copying files. Check available space and drive permissions.' 'Error'
    exit 1
}

Show-Alert 'Backup Complete' "Full runnable clone saved to:`n$destMirror" 'Information'
'@

Write-TextFile $BackupCmd "@echo off`r`npowershell -NoProfile -Sta -ExecutionPolicy Bypass -File `"%~dp0Backup Thunderbird.ps1`"`r`nexit /b %ERRORLEVEL%`r`n"

# Double-clickable shortcut inside the bundle
$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($BackupLnk)
$shortcut.TargetPath = $BackupCmd
$shortcut.WorkingDirectory = $TargetDir
$shortcut.WindowStyle = 7
if (Test-Path -LiteralPath $TbExe) { $shortcut.IconLocation = "$TbExe,0" }
$shortcut.Save()

Write-Output "Done! Double-click 'Backup Thunderbird' inside $TargetDir anytime to clone your setup."
