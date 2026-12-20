#Requires -Version 5.1
param(
    [Parameter(Position = 0)]
    [string]$TargetDir,
    [switch]$StartMenu
)

$ErrorActionPreference = 'Stop'
$ScriptName = $MyInvocation.MyCommand.Name

function Show-Usage {
    Write-Output "Usage: $ScriptName <path to ThunderbirdPortable> [-StartMenu]"
    Write-Output "   or: MAIL_BACKUP_DIR=<path to ThunderbirdPortable> $ScriptName [-StartMenu]"
    Write-Output "Example: $ScriptName 'D:\MailBackup\ThunderbirdPortable'"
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
$LauncherCmd = Join-Path $TargetDir 'Launch Thunderbird.cmd'

if (-not (Test-Path -LiteralPath $LauncherCmd)) {
    Write-Output "Error: $LauncherCmd not found. Run setup_portable_thunderbird.ps1 first."
    exit 1
}

$shortcutFolder = if ($StartMenu) {
    [Environment]::GetFolderPath('Programs')
} else {
    [Environment]::GetFolderPath('Desktop')
}
$shortcutPath = Join-Path $shortcutFolder 'Launch Thunderbird.lnk'

$shell = New-Object -ComObject WScript.Shell
$shortcut = $shell.CreateShortcut($shortcutPath)
$shortcut.TargetPath = $LauncherCmd
$shortcut.WorkingDirectory = $TargetDir
$shortcut.WindowStyle = 7
$shortcut.Save()

Write-Output "Shortcut created: $shortcutPath"
