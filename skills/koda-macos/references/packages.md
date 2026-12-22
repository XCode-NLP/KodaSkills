# Пакеты, инструменты и окружение

Руководство описывает установку и обновление инструментов в macOS: Homebrew, Brewfile, службы Homebrew, Command Line Tools, `xcode-select`, `mas`, альтернативные менеджеры пакетов и настройку `PATH` в zsh.

## Шаг 1. Проверь установленные инструменты

```sh
brew --version
brew --prefix
brew config
brew doctor
xcode-select -p
xcodebuild -version 2>/dev/null || true
pkgutil --pkg-info=com.apple.pkg.CLTools_Executables 2>/dev/null || true
echo "$PATH"
echo "$SHELL"
```

- `brew --prefix` возвращает `/opt/homebrew` на Apple Silicon и `/usr/local` на Intel. Не смешивай бинарники и библиотеки из разных префиксов.
- `brew doctor` показывает проблемы конфигурации, прав и `PATH`, но часть предупреждений может быть безобидной — разбирай каждое, а не отключай проверки.
- `xcode-select -p` указывает активный каталог разработчика. Если он указывает на удалённый Xcode или старый путь, исправь через `xcode-select --switch` или `xcode-select --reset`.

## Шаг 2. Работай с Homebrew

```sh
brew update
brew outdated
brew upgrade
brew install git jq ripgrep
brew install --cask firefox
brew info jq
brew list --versions
brew uninstall jq
brew cleanup
```

- **Формулы** — консольные и библиотечные пакеты (`brew install`), **cask** — приложения и другие артефакты для macOS (`brew install --cask`). Cask может устанавливать `.app`, `.pkg`, шрифты и плагины, поэтому проверяй источник и подпись устанавливаемого приложения.
- Обновляй точечно, если не нужен полный `brew upgrade`: `brew upgrade <формула>`, `brew outdated --formula`, `brew outdated --cask`.
- В сценариях и CI отключай автоматическое обновление перед установкой: `HOMEBREW_NO_AUTO_UPDATE=1 brew install ...`, иначе установка будет зависеть от сети и текущего состояния индекса.
- `brew cleanup` удаляет старые версии из `Cellar`; перед очисткой убедись, что не нужна откатная версия.
- Не запускай `brew` с `sudo`. Homebrew не должен устанавливать файлы от root в свой префикс; если `brew doctor` жалуется на права, исправь владельца каталога, а не запускай команду через `sudo`.

### Brewfile и воспроизводимая установка

```sh
brew bundle dump --file=Brewfile --force
brew bundle check --file=Brewfile
brew bundle install --file=Brewfile
brew bundle list --file=Brewfile
brew bundle cleanup --file=Brewfile
```

- `Brewfile` храни в репозитории рядом с проектом или в конфигурации рабочей машины; он фиксирует формулы, casks, taps и приложения из Mac App Store.
- Пример содержимого:

```ruby
tap "homebrew/cask"
brew "git"
brew "jq"
cask "firefox"
mas "Xcode", id: 497799835
```

- `brew bundle install` по умолчанию также обновляет уже установленные зависимости; для строгой проверки используй `brew bundle check` и при необходимости явные флаги из `brew bundle install --help`.
- `brew bundle cleanup` удаляет всё, чего нет в `Brewfile`; не запускай его на рабочей машине без проверки списка.
- `brew bundle exec -- <команда>` запускает команду в изолированном окружении сборки на основе зависимостей из `Brewfile` — полезно для воспроизводимых сборок без загрязнения основного префикса.

### Службы Homebrew

```sh
brew services list
brew services start <формула>
brew services stop <формула>
brew services restart <формула>
brew services run <формула>
```

- `brew services` управляет службами через `launchd`: без `sudo` создаёт агенты в `~/Library/LaunchAgents`, с `sudo` — демоны в `/Library/LaunchDaemons`.
- `start` регистрирует автозапуск при входе или загрузке, `run` запускает процесс без регистрации автозапуска.
- Если формула не поддерживает службу, `brew services` не поможет: подготовь собственный plist по [руководству по launchd](launchd.md).
- Переменные окружения службы можно задать в файле `~/.homebrew/services/<формула>.env` (строки `KEY=value`); изменения применяются после `brew services restart`.

### Несколько версий и изоляция

- Для разных мажорных версий используй версионированные формулы (`python@3.12`, `node@22` и т.п.) и проверяй `brew list --versions`.
- Некоторые формулы помечены как **keg-only** и не добавляются в `PATH` автоматически; их пути смотри в `brew info <формула>` и подключай точечно в окружении проекта, а не глобально.
- Переключение симлинков: `brew unlink <формула>` и `brew link <формула>`; `brew link --overwrite` перезаписывает чужие файлы в префиксе — используй осознанно.
- `brew extract` переносит старую версию формулы в собственный tap; это команда для разработчиков, и она меняет настройки Homebrew. Для разовой задачи лучше зафиксировать версию в `Brewfile` или использовать контейнер.
- Homebrew не поддерживает несколько префиксов в одной установке и перенос `/opt/homebrew` или `/usr/local`. Для настоящей изоляции используй контейнер, виртуальную машину или отдельного пользователя с собственной установкой.

## Шаг 3. Command Line Tools и Xcode

```sh
xcode-select --install
xcode-select -p
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
xcode-select --reset
xcodebuild -version
```

- `xcode-select --install` открывает диалог установки Command Line Tools (CLT): компиляторы, `git`, `make`, заголовки SDK.
- Для сборки проектов Xcode, SwiftUI и iOS нужен полный Xcode; переключение выполняется `xcode-select --switch`. Подробности по `xcodebuild` — в навыке `koda-swift`.
- После обновления Xcode или macOS может потребоваться принять лицензию: `sudo xcodebuild -license accept`.
- Проверить установленный пакет CLT: `pkgutil --pkg-info=com.apple.pkg.CLTools_Executables`. Для полноценной разработки на Swift и Xcode следуй навыку `koda-swift`.

## Шаг 4. Mac App Store и альтернативные менеджеры

- **`mas`** управляет приложениями из Mac App Store: `mas list`, `mas outdated`, `mas upgrade`, `mas install <id>`, `mas signin`, `mas signout`. Авторизация выполняется через `mas signin` или вход в App Store; не передавай пароль в командной строке и не храни его в сценариях. Установка приложений может требовать прав администратора.
- **MacPorts** (`port`): `sudo port selfupdate`, `port search`, `sudo port install`, `sudo port upgrade outdated`. Не смешивай MacPorts и Homebrew для одних и тех же библиотек: порядок `PATH` определит, какой бинарник запустится.
- **Nix** и `nix-darwin` дают декларативное и воспроизводимое окружение; для macOS-специфичных настроек используй `nix-darwin`, но учитывай, что он управляет системными файлами и требует отдельного обучения. Не подключай несколько менеджеров к одним и тем же путям без необходимости.

## Шаг 5. Настрой PATH и переменные окружения в zsh

macOS использует zsh как оболочку по умолчанию. Порядок чтения файлов запуска:

- `/etc/zshenv`, затем `~/.zshenv` — для всех запусков;
- `/etc/zprofile`, затем `~/.zprofile` — для оболочек входа (login shell);
- `/etc/zshrc`, затем `~/.zshrc` — для интерактивных оболочек;
- `/etc/zlogin`, затем `~/.zlogin` — для оболочек входа в конце.

Практические правила:

- `PATH` и `brew shellenv` добавляй в `~/.zprofile`, чтобы login-оболочка и графические приложения получали одинаковое окружение; интерактивные алиасы и функции — в `~/.zshrc`.
- Для Homebrew на Apple Silicon:

```sh
eval "$(/opt/homebrew/bin/brew shellenv)"
```

На Intel путь будет `/usr/local/bin/brew`. Не прописывай оба префикса одновременно.

- Не дублируй `PATH` при каждом запуске: проверяй наличие пути или используй `typeset -U path PATH`.
- Системный `path_helper` (вызывается из `/etc/zprofile`) собирает `PATH` из `/etc/paths` и `/etc/paths.d`. Если ты переопределяешь `PATH` в `~/.zprofile`, учитывай, что порядок может измениться; проверяй `whence -a <команда>` и `echo "$PATH"`.
- Переменные окружения для GUI-приложений, запущенных из Finder, не берутся из `~/.zshrc`. Для постоянных переменных используй `launchctl setenv` (действует до перезагрузки) или профиль конфигурации; для задач launchd задавай `EnvironmentVariables` в plist.
- Секреты не храни в `~/.zshrc`, `~/.zprofile` и `Brewfile`. Для токенов используй Keychain и `security` CLI, для SSH-ключей — `ssh-agent` и `UseKeychain` (см. [руководство по безопасности](security.md)).

## Проверка результата

- [ ] `brew doctor` не показывает ошибок прав и конфликтов `PATH`.
- [ ] `Brewfile` воспроизводимо устанавливает нужные пакеты, `brew bundle check` проходит.
- [ ] Активный набор инструментов (`xcode-select -p`) соответствует задаче; версии `brew`, `git`, `swift` видны в новом терминале.
- [ ] `PATH` не содержит дублей и путей от другого префикса; секретов в файлах запуска нет.
