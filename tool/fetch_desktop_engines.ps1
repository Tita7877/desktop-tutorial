$ErrorActionPreference = "Stop"

# Downloads the official sing-box and Xray-core builds used by the desktop app
# and unpacks the files into desktop/engine/windows.
#
#   powershell -ExecutionPolicy Bypass -File tool/fetch_desktop_engines.ps1

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$dest = Join-Path $root "desktop\engine\windows"
$temp = Join-Path $env:TEMP ("titavpn-engines-" + [guid]::NewGuid().ToString("N"))

function Get-VerifiedZip {
    param([string]$Url, [string]$Expected, [string]$Path)
    if ((Test-Path $Path) -and ((Get-FileHash $Path -Algorithm SHA256).Hash.ToLower() -eq $Expected)) {
        return
    }
    Write-Host "Downloading $(Split-Path $Path -Leaf)..."
    Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing
    $actual = (Get-FileHash $Path -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $Expected) {
        Remove-Item $Path -Force
        throw "SHA-256 mismatch: expected $Expected, got $actual"
    }
}

try {
    New-Item -ItemType Directory -Force $temp, $dest | Out-Null

    $singBoxZip = Join-Path $temp "sing-box.zip"
    Get-VerifiedZip `
        -Url "https://github.com/SagerNet/sing-box/releases/download/v1.14.10/sing-box-1.14.10-windows-amd64.zip" `
        -Expected "d7511909646e200c4e37ca518755d9c111d890eb41db7314e88c92c5f8005a77" `
        -Path $singBoxZip
    Expand-Archive $singBoxZip -DestinationPath (Join-Path $temp "sing-box") -Force

    $xrayZip = Join-Path $temp "xray.zip"
    Get-VerifiedZip `
        -Url "https://github.com/XTLS/Xray-core/releases/download/v26.11.9/Xray-windows-64.zip" `
        -Expected "1262522266337b824f07beb8e1375786b437683b3890105469088f8e17e0a69d" `
        -Path $xrayZip
    Expand-Archive $xrayZip -DestinationPath (Join-Path $temp "xray") -Force

    $singBoxDir = Get-ChildItem (Join-Path $temp "sing-box") -Directory | Select-Object -First 1
    Copy-Item (Join-Path $singBoxDir.FullName "sing-box.exe"), `
              (Join-Path $singBoxDir.FullName "libcronet.dll"), `
              (Join-Path $singBoxDir.FullName "LICENSE") $dest -Force

    $xrayDir = Join-Path $temp "xray"
    Copy-Item (Join-Path $xrayDir "xray.exe"), `
              (Join-Path $xrayDir "wintun.dll"), `
              (Join-Path $xrayDir "geoip.dat"), `
              (Join-Path $xrayDir "geosite.dat"), `
              (Join-Path $xrayDir "LICENSE"), `
              (Join-Path $xrayDir "LICENSE-Wintun") $dest -Force

    Write-Host "Engines are ready in $dest" -ForegroundColor Green
} finally {
    Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue
}
