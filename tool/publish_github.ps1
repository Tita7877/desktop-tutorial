param(
    [string]$Repo = 'Tita7877/desktop-tutorial',
    [string]$Tag = 'v1.0.7',
    [string]$Token = $env:GITHUB_TOKEN,
    [string]$AssetsDir = '',
    [switch]$CreateRepo,
    [switch]$MakePublic,
    [switch]$ForcePush,
    [switch]$Pages
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $AssetsDir) { $AssetsDir = Join-Path $root 'release' }

if (-not $Token) { $Token = $env:GH_TOKEN }
if (-not $Token) {
    Write-Host ''
    Write-Host 'Нужен GitHub token. Скрипт не сможет войти в аккаунт за вас.' -ForegroundColor Yellow
    Write-Host ''
    Write-Host '1. Создайте fine-grained token:' -ForegroundColor Cyan
    Write-Host '   https://github.com/settings/tokens?type=beta'
    Write-Host '   Repository access: Tita7877/desktop-tutorial (или All repositories)'
    Write-Host '   Permissions: Contents = Read and write, Pages = Read and write,'
    Write-Host '                Metadata = Read-only, Administration = Read and write'
    Write-Host ''
    Write-Host '2. Выполните:' -ForegroundColor Cyan
    Write-Host '   $env:GITHUB_TOKEN = "github_pat_..."'
    Write-Host '   powershell -ExecutionPolicy Bypass -File tool/publish_github.ps1 -CreateRepo -ForcePush -Pages'
    Write-Host ''
    Write-Host 'Либо опубликуйте папку через GitHub Desktop: Add existing repository → Publish.'
    exit 1
}

$headers = @{
    Authorization          = "Bearer $Token"
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
    'User-Agent'           = 'TitaVpnCL-publisher'
}
$api = 'https://api.github.com'

function Invoke-GitHub {
    param(
        [string]$Method,
        [string]$Path,
        [object]$Body
    )
    $params = @{
        Method  = $Method
        Uri     = "$api$Path"
        Headers = $headers
    }
    if ($null -ne $Body) {
        $params.Body = ($Body | ConvertTo-Json -Depth 12 -Compress)
        $params.ContentType = 'application/json; charset=utf-8'
    }
    return Invoke-RestMethod @params
}

function Get-Git {
    if ($env:GIT_EXE -and (Test-Path $env:GIT_EXE)) { return $env:GIT_EXE }
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $portable = Join-Path $env:USERPROFILE 'git-portable\cmd\git.exe'
    if (Test-Path $portable) { return $portable }
    throw 'Git не найден. Установите Git for Windows или GitHub Desktop.'
}

Write-Host "Репозиторий: $Repo" -ForegroundColor Cyan

# --- repo ------------------------------------------------------------------
$repoInfo = $null
try {
    $repoInfo = Invoke-GitHub -Method GET -Path "/repos/$Repo"
} catch {
    $status = $_.Exception.Response.StatusCode.value__
    if ($status -ne 404 -or -not $CreateRepo) {
        throw "Не удалось открыть $Repo (HTTP $status). Если репозиторий приватный, проверьте права токена. Для создания используйте -CreateRepo."
    }
    $name = ($Repo -split '/')[-1]
    Write-Host "Создаю репозиторий $Repo..." -ForegroundColor Yellow
    $repoInfo = Invoke-GitHub -Method POST -Path '/user/repos' -Body @{
        name        = $name
        description = 'TitaVpnCL — VPN client for Android, Android TV and Windows (Xray + sing-box)'
        homepage    = "https://$($Repo.Split('/')[0]).github.io/$name/"
        private     = $false
        has_issues  = $true
        has_wiki    = $false
    }
}

if ($MakePublic -and $repoInfo.private) {
    Write-Host 'Делаю репозиторий публичным...' -ForegroundColor Yellow
    $repoInfo = Invoke-GitHub -Method PATCH -Path "/repos/$Repo" -Body @{ private = $false }
}

$branch = $repoInfo.default_branch
if (-not $branch) { $branch = 'main' }

# --- git -------------------------------------------------------------------
$git = Get-Git
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
Push-Location $root
try {
    if (-not (Test-Path (Join-Path $root '.git'))) {
        Write-Host 'Инициализирую локальный git-репозиторий...' -ForegroundColor Yellow
        & $git init -b main | Out-Null
    }
    & $git config user.name 'Tita7877'
    & $git config user.email 'Tita7877@users.noreply.github.com'

    & $git add -A
    $changes = (& $git status --porcelain)
    if ($changes) {
        & $git commit -m 'TitaVpnCL 1.0.7: Android, Android TV and Windows' | Out-Null
    }

    $cleanRemote = "https://github.com/$Repo.git"
    $authRemote = "https://x-access-token:$Token@github.com/$Repo.git"
    $remotes = @(& $git remote)
    if ($remotes -contains 'origin') {
        & $git remote set-url origin $cleanRemote
    } else {
        & $git remote add origin $cleanRemote
    }

    Write-Host "Пуш в $Repo ($branch)..." -ForegroundColor Yellow
    & $git remote set-url origin $authRemote
    $oldPrompt = $env:GIT_TERMINAL_PROMPT
    $env:GIT_TERMINAL_PROMPT = '0'
    try {
        if ($ForcePush) {
            & $git push --force origin "HEAD:$branch"
        } else {
            & $git push origin "HEAD:$branch"
        }
        if ($LASTEXITCODE -ne 0) {
            throw "git push завершился с ошибкой. Если в репозитории уже есть файлы, повторите с -ForcePush (они будут заменены)."
        }
    } finally {
        $env:GIT_TERMINAL_PROMPT = $oldPrompt
        & $git remote set-url origin $cleanRemote
    }
} finally {
    $ErrorActionPreference = $oldEap
    Pop-Location
}

# --- release ---------------------------------------------------------------
if (-not (Test-Path $AssetsDir)) {
    throw "Нет папки с релизными файлами: $AssetsDir"
}

$release = $null
try {
    $release = Invoke-GitHub -Method GET -Path "/repos/$Repo/releases/tags/$Tag"
} catch {
    $status = $_.Exception.Response.StatusCode.value__
    if ($status -ne 404) { throw }
}

$notes = Join-Path $root 'RELEASE_NOTES.md'
if (-not (Test-Path $notes)) { $notes = Join-Path $AssetsDir 'README.txt' }
$releaseBody = Get-Content $notes -Raw -Encoding UTF8
if (-not $release) {
    Write-Host "Создаю релиз $Tag..." -ForegroundColor Yellow
    $release = Invoke-GitHub -Method POST -Path "/repos/$Repo/releases" -Body @{
        tag_name         = $Tag
        target_commitish = $branch
        name             = 'TitaVpnCL 1.0.7'
        body             = $releaseBody
        draft            = $false
        prerelease       = $false
    }
} else {
    Write-Host "Релиз $Tag уже существует, обновляю описание." -ForegroundColor Yellow
    $release = Invoke-GitHub -Method PATCH -Path "/repos/$Repo/releases/$($release.id)" -Body @{
        name = 'TitaVpnCL 1.0.7'
        body = $releaseBody
    }
}

$existing = @{}
try {
    $assets = Invoke-GitHub -Method GET -Path "/repos/$Repo/releases/$($release.id)/assets?per_page=100"
    foreach ($a in $assets) { $existing[$a.name] = $a.id }
} catch {}

$files = Get-ChildItem $AssetsDir -File | Sort-Object Name
foreach ($file in $files) {
    if ($existing.ContainsKey($file.Name)) {
        Write-Host "Удаляю старый asset $($file.Name)..." -ForegroundColor DarkGray
        Invoke-GitHub -Method DELETE -Path "/repos/$Repo/releases/assets/$($existing[$file.Name])" | Out-Null
    }
    $sizeMb = [math]::Round($file.Length / 1MB, 1)
    Write-Host "Загружаю $($file.Name) ($sizeMb МБ)..." -ForegroundColor Cyan
    $uploadUrl = "https://uploads.github.com/repos/$Repo/releases/$($release.id)/assets?name=$([uri]::EscapeDataString($file.Name))"
    $result = Invoke-RestMethod -Method POST -Uri $uploadUrl -Headers $headers `
        -ContentType 'application/octet-stream' -InFile $file.FullName -TimeoutSec 7200
    Write-Host "  OK: $($result.browser_download_url)" -ForegroundColor Green
}

# --- repo metadata ---------------------------------------------------------
try {
    Invoke-GitHub -Method PATCH -Path "/repos/$Repo" -Body @{
        description = 'TitaVpnCL — VPN client for Android, Android TV and Windows (Xray + sing-box)'
        homepage    = "https://$($Repo.Split('/')[0]).github.io/$(($Repo -split '/')[-1])/"
    } | Out-Null
    Invoke-GitHub -Method PUT -Path "/repos/$Repo/topics" -Body @{
        names = @('vpn', 'xray', 'sing-box', 'android', 'android-tv', 'windows', 'flutter', 'reality', 'hysteria2')
    } | Out-Null
} catch {
    Write-Host 'Метаданные репозитория не обновлены (не критично).' -ForegroundColor DarkYellow
}

# --- pages -----------------------------------------------------------------
if ($Pages) {
    Write-Host 'Включаю GitHub Pages (docs/)...' -ForegroundColor Yellow
    $pagesBody = @{ source = @{ branch = $branch; path = '/docs' } }
    try {
        Invoke-GitHub -Method POST -Path "/repos/$Repo/pages" -Body $pagesBody | Out-Null
    } catch {
        try {
            Invoke-GitHub -Method PUT -Path "/repos/$Repo/pages" -Body $pagesBody | Out-Null
        } catch {
            Write-Host 'Не удалось включить Pages автоматически. Включите вручную: Settings → Pages → main /docs.' -ForegroundColor Yellow
        }
    }
}

$owner = $Repo.Split('/')[0]
$name = ($Repo -split '/')[-1]
Write-Host ''
Write-Host 'Готово!' -ForegroundColor Green
Write-Host "Репозиторий: https://github.com/$Repo"
Write-Host "Релиз:       https://github.com/$Repo/releases/tag/$Tag"
Write-Host "Лендинг:     https://$owner.github.io/$name/"
