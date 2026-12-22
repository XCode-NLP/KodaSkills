# launchd: агенты, демоны и управление службами

`launchd` — менеджер служб macOS. Он запускает процессы при загрузке, входе пользователя, по расписанию и по событиям, а также поддерживает их жизнь. В отличие от `cron`, служба описывается plist-файлом и управляется через `launchctl`.

## Шаг 1. Выбери тип службы и домен

| Тип | Каталог | Домен | Кто запускает |
|---|---|---|---|
| Пользовательский агент | `~/Library/LaunchAgents` | `gui/<uid>` | Пользователь после входа в графический сеанс |
| Агент для всех пользователей | `/Library/LaunchAgents` | `gui/<uid>` каждого пользователя | Каждый пользователь после входа |
| Системный демон | `/Library/LaunchDaemons` | `system` | root при загрузке, до входа пользователя |
| Встроенные службы Apple | `/System/Library/LaunchAgents`, `/System/Library/LaunchDaemons` | соответствующий домен | Система; не редактируй эти файлы |

Домены `launchctl`:

- `system` — общесистемный домен, изменения требуют root;
- `gui/<uid>` — графический сеанс пользователя, для текущего пользователя `gui/$(id -u)`;
- `user/<uid>` — пользовательский домен, существует независимо от входа в графический сеанс;
- `session/<asid>` — домен сессии аудита;
- `pid/<pid>` — домен конкретного процесса.

Для обычных пользовательских задач используй `~/Library/LaunchAgents` и домен `gui/$(id -u)`. Демон нужен только тогда, когда процесс должен работать до входа пользователя или от root.

Требования к файлам:

- plist системного демона в `/Library/LaunchDaemons` должен принадлежать `root:wheel` и быть недоступен для записи группе и остальным: `sudo chown root:wheel <файл>` и `sudo chmod 644 <файл>`.
- plist пользовательского агента должен принадлежать пользователю и также не быть доступен для записи другим.
- Имя файла по соглашению совпадает с `Label`: `<Label>.plist`.

## Шаг 2. Составь plist

Минимальные ключи и часто используемые настройки:

| Ключ | Тип | Назначение |
|---|---|---|
| `Label` | строка | Уникальный идентификатор службы, обычно в обратном порядке домена |
| `Program` | строка | Абсолютный путь к исполняемому файлу |
| `ProgramArguments` | массив строк | Аргументы; первый элемент — программа, если `Program` не задан |
| `RunAtLoad` | boolean | Запускать сразу после загрузки службы; по возможности избегай лишних запусков |
| `KeepAlive` | boolean или словарь | Перезапускать процесс; словарь задаёт условия (например, `SuccessfulExit`) |
| `StartInterval` | число | Запуск каждые N секунд; пропуски во время сна не догоняются |
| `StartCalendarInterval` | словарь или массив | Запуск по календарю (`Minute`, `Hour`, `Day`, `Weekday`, `Month`); после сна пропущенный запуск выполняется один раз |
| `StandardOutPath` | строка | Файл для стандартного вывода |
| `StandardErrorPath` | строка | Файл для стандартного вывода ошибок |
| `WorkingDirectory` | строка | Рабочий каталог процесса |
| `EnvironmentVariables` | словарь строк | Переменные окружения процесса |
| `ProcessType` | строка | `Background`, `Standard`, `Adaptive`, `Interactive` — влияет на приоритеты и ограничения ресурсов |
| `ThrottleInterval` | число | Минимальный интервал между перезапусками, по умолчанию 10 секунд |
| `Disabled` | boolean | Не загружать службу по умолчанию; состояние также хранится в launchd и меняется через `launchctl enable/disable` |
| `MachServices` | словарь | Имена Mach-сервисов для XPC |
| `WatchPaths`, `QueueDirectories` | массив строк | Запуск по изменению путей или непустому каталогу; используй осторожно, события легко пропустить |

Важные особенности:

- `launchd` не запускает команду через оболочку. Если нужна оболочка, укажи явно `/bin/sh` или `/bin/zsh` и `-c` в `ProgramArguments`; массив аргументов передаётся без разбора кавычек и перенаправлений.
- Окружение службы минимально и не совпадает с окружением терминала: задавай `PATH` и другие переменные в `EnvironmentVariables`, не рассчитывай на `~/.zshrc`.
- `Program` должен быть абсолютным путём; относительные пути и `~` не раскрываются.
- `KeepAlive` подразумевает `RunAtLoad`. Для коротких периодических задач достаточно `StartCalendarInterval` или `StartInterval`, без `KeepAlive`.
- `StartInterval` и `StartCalendarInterval` независимы друг от друга. Если нужен один механизм, не задавай оба.
- Не указывай `OnDemand` и `ServiceIPC` — они устарели.

Шаблоны: [LaunchAgent](../assets/launchagent.plist), [LaunchDaemon](../assets/launchdaemon.plist). Проверяй синтаксис:

```sh
plutil -lint ~/Library/LaunchAgents/com.example.agent.plist
plutil -p ~/Library/LaunchAgents/com.example.agent.plist
```

Редактировать plist из сценария удобно через `/usr/libexec/PlistBuddy`, но проще подготовить корректный файл целиком и проверить `plutil -lint`.

## Шаг 3. Управляй службой через launchctl

Современные подкоманды `launchctl` используют домены и цели-службы:

```sh
uid=$(id -u)

# Загрузить пользовательский агент в графический домен
launchctl bootstrap "gui/${uid}" "$HOME/Library/LaunchAgents/com.example.agent.plist"

# Выгрузить агент
launchctl bootout "gui/${uid}/com.example.agent"

# Принудительно запустить (или перезапустить с -k)
launchctl kickstart -k "gui/${uid}/com.example.agent"

# Посмотреть состояние службы
launchctl print "gui/${uid}/com.example.agent"

# Запретить или разрешить автозагрузку
launchctl disable "gui/${uid}/com.example.agent"
launchctl enable "gui/${uid}/com.example.agent"

# Список загруженных служб и отключённых служб домена
launchctl list
launchctl print-disabled "gui/${uid}"
```

Для системного демона команды выполняются с `sudo` и доменом `system`:

```sh
sudo launchctl bootstrap system /Library/LaunchDaemons/com.example.daemon.plist
sudo launchctl print system/com.example.daemon
sudo launchctl bootout system/com.example.daemon
```

Замечания:

- Старые команды `launchctl load`, `unload`, `start`, `stop` считаются устаревшими; для новых задач используй `bootstrap`, `bootout`, `kickstart`, `enable`, `disable`.
- `launchctl print` выдаёт подробное состояние: путь к plist, PID, последний код выхода, окружение, файлы вывода. Формат вывода не является стабильным API, не разбирай его в автоматизации.
- `launchctl list` показывает три колонки: PID (если процесс запущен), последний код выхода (отрицательное значение — номер сигнала) и `Label`. Пустой PID при ненулевом коде выхода — повод смотреть журналы.
- После изменения plist выполни `bootout`, затем `bootstrap`; для системного демона — с `sudo`.
- Если служба отключена, `bootstrap` не загрузит её, пока не выполнишь `enable`.

## Шаг 4. Отлаживай запуск

```sh
# Состояние и причина запуска
launchctl print "gui/$(id -u)/com.example.agent"
launchctl blame "gui/$(id -u)/com.example.agent"

# Журнал launchd и службы
log show --last 10m --style compact --predicate 'process == "launchd"'
log show --last 10m --style compact --predicate 'subsystem == "com.apple.xpc.launchd"'
log stream --style compact --predicate 'process == "launchd"'
```

Типичные причины проблем:

- **Служба не загружается:** неверный путь, plist не прошёл `plutil -lint`, неверный домен, файл принадлежит не тому пользователю или доступен для записи другим, служба отключена через `disable`.
- **Процесс сразу завершается:** ошибка в аргументах, отсутствует `PATH` или переменная окружения, неверный рабочий каталог, нет прав на файл. Смотри `StandardErrorPath` и `launchctl print`.
- **Служба запускается слишком часто:** `KeepAlive` перезапускает упавший процесс; проверь код выхода и добавь `ThrottleInterval`, но лучше исправь причину падения.
- **Задача не выполняется по расписанию:** ноутбук спал; `StartInterval` пропускает интервалы во сне, `StartCalendarInterval` выполняет пропущенный запуск после пробуждения. Проверь часовой пояс и системное время.
- **Скрипт работает из терминала, но не из launchd:** почти всегда разница в окружении, рабочем каталоге или правах TCC. Задай абсолютные пути, `WorkingDirectory`, `EnvironmentVariables` и проверь, не требуется ли разрешение «Полный доступ к диску» или доступ к папкам.

## Шаг 5. Учитывай отличия от cron

- `cron` на macOS работает, но его задачи не догоняют пропуски после сна и имеют урезанное окружение; для администрирования macOS предпочитай `launchd`.
- Задачи `cron` могут не иметь доступа к защищённым каталогам из-за TCC; для чтения таких файлов `cron` требуется «Полный доступ к диску», что расширяет права. Лучше запускать задачу через LaunchAgent от имени пользователя.
- `launchd` умеет запускать службы по событиям (пути, XPC, сетевые события), поддерживает `KeepAlive`, ограничения ресурсов и единую запись событий в журнал (`log show`).
- Для приложений, распространяемых как `.app`, встроенные агенты и элементы входа регистрируй через `SMAppService` (фреймворк `ServiceManagement`, macOS 13+): `SMAppService.agent(plistName:)`, `SMAppService.daemon(plistName:)`, `SMAppService.loginItem(identifier:)`, `register()` и `unregister()`. Не клади plist в `~/Library/LaunchAgents` вручную из приложения без необходимости.

## Проверка результата

- [ ] `plutil -lint` проходит без ошибок; владелец и права plist корректны.
- [ ] Служба загружена в правильный домен, `launchctl print` показывает ожидаемое состояние.
- [ ] В `StandardOutPath` и `StandardErrorPath` нет неожиданных ошибок; `log show` не содержит отказов launchd.
- [ ] Пути в plist абсолютные, окружение задано явно, `KeepAlive` и расписание не конфликтуют.
