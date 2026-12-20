$ErrorActionPreference = 'Stop'

$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$script = Join-Path $root 'installer\TitaVpnCL.iss'
$source = Join-Path $root 'dist\TitaVpnCL-1.0.7-windows-x64'

if (-not (Test-Path $source)) {
    throw "Сначала соберите Windows-версию: нет папки $source"
}

$iscc = 'C:\Program Files\Inno Setup 7\ISCC.exe'
if (-not (Test-Path $iscc)) {
    $cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if (-not $cmd) {
        throw 'Inno Setup 7 не найден. Установите его или укажите путь к ISCC.exe.'
    }
    $iscc = $cmd.Source
}

& $iscc $script
if ($LASTEXITCODE -ne 0) { throw "ISCC завершился с кодом $LASTEXITCODE" }

$setup = Join-Path $root 'dist\TitaVpnCL-Setup.exe'
Get-Item $setup | Select-Object FullName, @{n='MB';e={[math]::Round($_.Length/1MB,1)}}
