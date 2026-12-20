#Requires -Version 5.1
param(
    [Parameter(Position = 0)]
    [string]$First,
    [Parameter(Position = 1)]
    [string]$Second
)

$ErrorActionPreference = 'Stop'
$ScriptName = $MyInvocation.MyCommand.Name

function Show-Usage {
    Write-Output "Usage: $ScriptName <path to ThunderbirdPortable> <path to BackupDestination>"
    Write-Output "   or: MAIL_BACKUP_DIR=<path to ThunderbirdPortable> $ScriptName <path to BackupDestination>"
    Write-Output "   or, from inside the bundle: $ScriptName <path to BackupDestination>"
    Write-Output "Example: $ScriptName 'D:\MailBackup\ThunderbirdPortable' 'E:\MailBackup\ThunderbirdPortable_Backup'"
}

if ($Second) {
    $SourceBundle = $First
    $DestMirror = $Second
} elseif ($First -and $env:MAIL_BACKUP_DIR) {
    $SourceBundle = $env:MAIL_BACKUP_DIR
    $DestMirror = $First
} elseif ($First -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Profile'))) {
    $SourceBundle = $PSScriptRoot
    $DestMirror = $First
} else {
    Show-Usage
    exit 1
}

$SourceBundle = (Resolve-Path -LiteralPath $SourceBundle).Path
$SourceProfile = Join-Path $SourceBundle 'Profile'

# 1. Verify the portable bundle has a non-empty Profile
if (-not (Test-Path -LiteralPath $SourceProfile) -or -not (Get-ChildItem -LiteralPath $SourceProfile -Force)) {
    Write-Output "Error: Source Profile folder not found or empty at: $SourceProfile"
    exit 1
}

# 2. Abort if Thunderbird is currently running against this profile
$running = Get-CimInstance Win32_Process -Filter "Name = 'thunderbird.exe'" |
    Where-Object { $_.CommandLine -and $_.CommandLine -like "*$SourceProfile*" }
if ($running) {
    Write-Output 'Error: Portable Thunderbird is currently open.'
    Write-Output 'Please quit Thunderbird before backing up to avoid SQLite database corruption.'
    exit 1
}

# 3. Refuse overlapping source/destination and create the destination folder
$DestMirror = [System.IO.Path]::GetFullPath($DestMirror).TrimEnd('\')
$sep = [System.IO.Path]::DirectorySeparatorChar
if ($DestMirror -eq $SourceBundle -or
    $DestMirror.StartsWith($SourceBundle + $sep, [System.StringComparison]::OrdinalIgnoreCase) -or
    $SourceBundle.StartsWith($DestMirror + $sep, [System.StringComparison]::OrdinalIgnoreCase)) {
    Write-Output "Error: destination and source must not contain each other: $DestMirror"
    exit 1
}

New-Item -ItemType Directory -Force -Path $DestMirror | Out-Null

Write-Output 'Backing up entire portable Thunderbird bundle (App + Launcher + Profile + Inboxes)...'
Write-Output "  Source:      $SourceBundle"
Write-Output "  Destination: $DestMirror"
Write-Output ''

# 4. Copy the bundle incrementally without deleting anything in the backup
# Mail removed from the source (e.g. deleted on the server) stays in the backup.
$excludedDirs = @('cache2', 'startupCache', 'shader-cache', 'crashes', 'minidumps') |
    ForEach-Object { Join-Path $SourceProfile $_ }
$excludedFiles = @('.parentlock', 'parent.lock', 'lock') |
    ForEach-Object { Join-Path $SourceProfile $_ }
$robocopyArgs = @($SourceBundle, $DestMirror, '/E', '/R:2', '/W:2', '/NP', '/XD') + $excludedDirs + @('/XF') + $excludedFiles

& robocopy.exe @robocopyArgs
if ($LASTEXITCODE -ge 8) {
    Write-Output 'Error: robocopy reported a failure.'
    exit 1
}

Write-Output ''
Write-Output 'Full portable bundle backup complete!'
Write-Output "  Runnable Mirror: $DestMirror"
