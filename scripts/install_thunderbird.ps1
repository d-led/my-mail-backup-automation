#Requires -Version 5.1

$ErrorActionPreference = 'Stop'

function Find-ThunderbirdInstall {
    @('C:\Program Files\Mozilla Thunderbird', 'C:\Program Files (x86)\Mozilla Thunderbird') |
        Where-Object { [System.IO.File]::Exists([System.IO.Path]::Combine($_, 'thunderbird.exe')) } |
        Select-Object -First 1
}

if (Find-ThunderbirdInstall) {
    Write-Output 'Thunderbird already installed.'
    exit 0
}

if (Get-Command choco.exe -ErrorAction SilentlyContinue) {
    Write-Output 'Installing Thunderbird via Chocolatey...'
    & choco.exe install thunderbird -y --no-progress
    if ($LASTEXITCODE -ne 0) { throw "choco install thunderbird failed ($LASTEXITCODE)" }
} else {
    Write-Output 'Downloading Thunderbird from thunderbird.net...'
    $installer = Join-Path $env:TEMP 'thunderbird-setup.exe'
    Invoke-WebRequest -Uri 'https://download.mozilla.org/?product=thunderbird-latest-ssl&os=win64&lang=en-US' -OutFile $installer -UseBasicParsing
    $process = Start-Process -FilePath $installer -ArgumentList '/S' -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw "Thunderbird installer failed ($($process.ExitCode))" }
}

if (-not (Find-ThunderbirdInstall)) {
    throw 'Thunderbird installation not found after install.'
}
Write-Output 'Installed Thunderbird.'
