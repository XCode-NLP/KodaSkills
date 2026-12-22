---
name: koda-macos
description: "Используй при работе с macOS и администрировании: launchd и службы, Homebrew и пакеты, права доступа и карантин, подпись и нотаризация приложений, песочница, файловая система и APFS, сеть и диагностика, автоматизация через скрипты и безопасность macOS."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [macos, launchd, homebrew, подпись, безопасность]
---

# Работа с macOS и администрирование

Сначала определи версию системы и окружение, затем открывай только нужные материалы из `references/`. Не предполагай версию macOS, архитектуру и установленные инструменты — проверяй их командами.

## Шаг 1. Определи версию и окружение

```sh
sw_vers
uname -m
sysctl -n hw.optional.arm64 2>/dev/null || true
xcode-select -p
brew --version
launchctl version
csrutil status
```

- `sw_vers -productVersion` и `sw_vers -buildVersion` дают точную версию и сборку; сверяй возможности с [Apple Support](https://support.apple.com/guide/security/welcome/web) и [developer.apple.com/documentation](https://developer.apple.com/documentation/).
- `arm64` — Apple Silicon, `x86_64` — Intel или процесс под Rosetta 2; проверь `sysctl -n sysctl.proc_translated`.
- `xcode-select -p` показывает активный каталог инструментов: `/Library/Developer/CommandLineTools` или `/Applications/Xcode.app/Contents/Developer`.
- Актуальные версии и уязвимости не бери из памяти: проверяй по официальной документации, [GitHub Advisories](https://github.com/advisories) и [NVD](https://nvd.nist.gov/).

## Шаг 2. Выбери раздел

| Задача                                                                                   | Материал                                                                         |
|------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------|
| Версии, архитектуры, APFS, каталоги, SIP, Gatekeeper, TCC, карантин, расширения          | [references/system-basics.md](references/system-basics.md)                       |
| launchd: агенты и демоны, plist, `launchctl`, журналы, отладка                           | [references/launchd.md](references/launchd.md)                                   |
| Homebrew, Brewfile, CLT, `xcode-select`, `mas`, PATH в zsh                               | [references/packages.md](references/packages.md)                                 |
| `codesign`, `spctl`, нотаризация, entitlements, песочница, `.app`/`.dmg`/`.pkg`          | [references/signing-and-notarization.md](references/signing-and-notarization.md) |
| `diskutil`, снимки APFS, Time Machine, права, ACL, поиск, архивы                         | [references/filesystem-and-disks.md](references/filesystem-and-disks.md)         |
| Сеть: интерфейсы, DNS, прокси, `pf`, firewall, Wi-Fi, VPN, диагностика                   | [references/network.md](references/network.md)                                   |
| Автоматизация: `osascript`, `shortcuts`, `defaults`, `sips`, `open`, `cron`              | [references/automation.md](references/automation.md)                             |
| Диагностика и производительность: `log`, `sample`, `spindump`, `fs_usage`, `sysdiagnose` | [references/diagnostics.md](references/diagnostics.md)                           |
| Безопасность: FileVault, firewall, Keychain, SSH, `sudo`, MDM, аудит, резервные копии    | [references/security.md](references/security.md)                                 |

## Ключевые правила

- Не отключай SIP и Gatekeeper без крайней необходимости; не снимай `com.apple.quarantine` с файла, источник которого не проверен.
- Учитывай архитектуру: на Apple Silicon Homebrew ставится в `/opt/homebrew`, на Intel — в `/usr/local`; не смешивай бинарники разных архитектур.
- Системные изменения (`sudo`, `/Library/LaunchDaemons`, правка `/etc`) выполняй только по явному запросу; для пользовательских задач предпочитай `~/Library/LaunchAgents` и `launchctl bootstrap gui/$(id -u)`.
- Для периодических задач используй `launchd`, а не `cron`: `StartCalendarInterval` догоняет пропущенные запуски после сна.
- Подписывай с `--options runtime` и `--timestamp`; не используй `--deep` при подписи (устарел с macOS 13), проверяй вложенный код по порядку.
- Секреты храни в Keychain, а не в `defaults`, plist, переменных окружения и сценариях.
- Сценарии командной оболочки пиши по навыку `koda-shell`, проекты Swift, SwiftUI и Xcode — по навыку `koda-swift`, платформенные задачи iOS — по навыку `koda-ios`; не дублируй их здесь.

Шаблоны: [LaunchAgent](assets/launchagent.plist), [LaunchDaemon](assets/launchdaemon.plist), [entitlements песочницы](assets/app-sandbox.entitlements), [исключения hardened runtime](assets/hardened-runtime.entitlements). Проверочные сценарии: [диагностика](scripts/macos-diagnostics.sh), [проверка подписи](scripts/verify-app-signature.sh).

## Проверка результата

После изменения проверь plist через `plutil -lint`, сценарии — через `bash -n` и `shellcheck`, службу — через `launchctl print` и `log show`, подпись — через `codesign --verify --deep --strict` и `spctl --assess`. В отчёте отделяй выполненные проверки от рекомендаций и перечисляй изменённые файлы.
