# Публикация TitaVpnCL на GitHub

Репозиторий уже подготовлен локально в `E:\lm\TitaVPN`:

- исходники, документация, лендинг `docs/index.html`;
- два git-коммита в ветке `main`;
- релизные файлы в `release/`;
- скрипт `tool/publish_github.ps1`.

Осталось войти в GitHub. **Пароль или токен в чат присылать не нужно** — есть два
безопасных способа.

## Вариант 1. GitHub Desktop (проще всего)

1. Установите [GitHub Desktop](https://desktop.github.com/) и войдите в аккаунт
   `Tita7877`.
2. **File → Add local repository** → выберите `E:\lm\TitaVPN`.
3. Нажмите **Publish repository**.
   - Name: `desktop-tutorial`
   - Description: `TitaVpnCL — VPN client for Android, Android TV and Windows`
   - Снимите галочку «Keep this code private», если хотите публичный репозиторий
     и бесплатный GitHub Pages.
4. Если репозиторий уже существует и в нём есть старые файлы, GitHub Desktop
   предложит сделать force push или создать новую ветку. Для полной замены
   используйте вариант 2 с `-ForcePush`.

После публикации:

- **Releases → Draft a new release** → tag `v1.0.7`, title `TitaVpnCL 1.0.7`,
  описание из `RELEASE_NOTES.md`.
- Прикрепите файлы из `release/` (кроме `.gitignore`).
- **Settings → Pages** → Source: `Deploy from a branch`, Branch: `main`, Folder:
  `/docs`.
- **Settings → Social preview** → загрузите `assets/branding/github-banner.png`.

## Вариант 2. Токен и один скрипт

1. Создайте **fine-grained token**:
   <https://github.com/settings/tokens?type=beta>
   - Repository access: `Tita7877/desktop-tutorial` (или All repositories).
   - Permissions: **Contents: Read and write**, **Pages: Read and write**,
     **Metadata: Read-only**, **Administration: Read and write**.
2. В PowerShell:

   ```powershell
   cd E:\lm\TitaVPN
   $env:GITHUB_TOKEN = "github_pat_..."
   powershell -ExecutionPolicy Bypass -File tool\publish_github.ps1 -CreateRepo -ForcePush -Pages
   ```

Скрипт:

- создаст репозиторий, если его нет (`-CreateRepo`);
- сделает public (`-MakePublic`, если нужно);
- запушит `main` (с `-ForcePush` заменяет существующие файлы);
- создаст релиз `v1.0.7`;
- загрузит все файлы из `release/` (APK, AAB, setup.exe, zip, SHA256SUMS);
- включит GitHub Pages для `docs/`;
- обновит описание, homepage и topics.

Без `-ForcePush` пуш может быть отклонён, если в репозитории уже есть коммиты.
Без `-Pages` Pages нужно включить вручную.

## Вариант 3. GitHub CLI

Если установлен `gh`:

```powershell
gh auth login
gh repo create Tita7877/desktop-tutorial --public --source . --remote origin --push
```

Затем создайте релиз вручную или запустите `tool/publish_github.ps1` с
`GITHUB_TOKEN` (токен можно получить через `gh auth token`).

## Google Play

`release/TitaVpnCL-1.0.7-play.aab` готов к загрузке в Play Console. Публикация
требует **вашего** аккаунта Google Play ($25), проверки личности и 2FA — это
нельзя сделать из этого окружения. Пошаговая инструкция:
[`store/play/PLAY_CONSOLE_GUIDE.md`](store/play/PLAY_CONSOLE_GUIDE.md).

## Проверка после публикации

- `https://github.com/Tita7877/desktop-tutorial`
- `https://github.com/Tita7877/desktop-tutorial/releases/tag/v1.0.7`
- `https://tita7877.github.io/desktop-tutorial/`
- кнопки скачивания на лендинге должны вести на файлы релиза.

## Если репозиторий приватный

GitHub Pages для приватных репозиториев доступен только на платном тарифе.
Проще сделать репозиторий публичным (`-MakePublic`) — исходники и так
распространяются по GPL-3.0.
