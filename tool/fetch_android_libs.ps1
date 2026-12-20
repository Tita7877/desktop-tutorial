$ErrorActionPreference = "Stop"

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))

function Get-VerifiedAar {
    param(
        [string]$Url,
        [string]$Expected,
        [string]$Destination,
        [string]$Label
    )
    if (Test-Path $Destination) {
        $existing = (Get-FileHash $Destination -Algorithm SHA256).Hash.ToLower()
        if ($existing -eq $Expected) {
            Write-Host "$Label already present and verified." -ForegroundColor Green
            return
        }
        Write-Host "Existing $Label has wrong hash, re-downloading..." -ForegroundColor Yellow
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $Destination) | Out-Null
    Write-Host "Downloading $Label..."
    Invoke-WebRequest -Uri $Url -OutFile $Destination -UseBasicParsing
    $actual = (Get-FileHash $Destination -Algorithm SHA256).Hash.ToLower()
    if ($actual -ne $Expected) {
        Remove-Item $Destination -Force
        throw "SHA-256 mismatch for $Label`: expected $Expected, got $actual"
    }
    Write-Host "Saved $Destination" -ForegroundColor Green
}

# Xray-core (libXray / AndroidLibXrayLite)
Get-VerifiedAar `
    -Url "https://github.com/2dust/AndroidLibXrayLite/releases/download/v26.12.11/libv2ray.aar" `
    -Expected "228e169a49c44a7f49474c8eff900201c035f2e1abe16088dfeeaee491544d20" `
    -Destination (Join-Path $root "android\app\libs\libv2ray.aar") `
    -Label "libv2ray.aar"

# sing-box (libbox)
Get-VerifiedAar `
    -Url "https://github.com/QUSAD-prod/sing_box/releases/download/libbox-for-1.1.1/libbox.aar" `
    -Expected "7c98aae94b7799a5bb0ec77ac204ae5a62c83bd5c51ebaa3c964209fd1dafde2" `
    -Destination (Join-Path $root "android\libs\libbox.aar") `
    -Label "libbox.aar"

# Strip the duplicate go/* classes and make the Go runtime load explicit.
$python = Get-Command python -ErrorAction SilentlyContinue
if ($python) {
    & $python.Source (Join-Path $root "tool\prepare_dual_core_libs.py")
    if ($LASTEXITCODE -ne 0) { throw "prepare_dual_core_libs.py failed" }
} else {
    Write-Host "Python not found: run tool/prepare_dual_core_libs.py manually." -ForegroundColor Yellow
}
