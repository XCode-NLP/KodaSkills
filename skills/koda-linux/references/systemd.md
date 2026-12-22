# systemd: юниты, журналы и отладка служб

Руководство по юнитам и `systemctl`, журналу `journald`, drop-in файлам, зависимостям, sandbox-директивам, таймерам вместо cron, `systemd-analyze` и разбору падений служб. Смежные материалы: [загрузка и ядро](boot-kernel.md), [ресурсы и cgroups](processes-memory-cgroups.md), [безопасность](security.md), [диагностика](diagnostics.md).

## Шаг 1. Основы юнитов

| Тип | Назначение | Пример |
|---|---|---|
| `.service` | Служба (процесс) | `nginx.service` |
| `.timer` | Запуск по расписанию или после задержки | `logrotate.timer` |
| `.socket` | Сокет, активирующий службу по запросу | `docker.socket` |
| `.target` | Группа юнитов и точка синхронизации | `multi-user.target` |
| `.path` | Запуск при изменении файла или каталога | `systemd-update-utmp-runlevel.path` |
| `.mount`, `.automount` | Монтирование | `tmp.mount` |
| `.slice` | Группа для иерархии cgroups | `system.slice` |
| `.scope` | Группа, созданная внешним процессом | сессия, `systemd-run --scope` |

Расположение и приоритет:

1. `/etc/systemd/system/` — администратор.
2. `/run/systemd/system/` — временно, до перезагрузки.
3. `/usr/lib/systemd/system/` (и `/lib/systemd/system/` на старых системах) — пакеты.

Одноимённый юнит в `/etc` перекрывает файл пакета. Маскирование — символическая ссылка на `/dev/null` (`systemctl mask`). Пользовательские юниты лежат в `~/.config/systemd/user/` и управляются с `--user`.

**Не редактируй файлы в `/usr/lib/systemd/system/`:** их перезапишет обновление пакета. Используй `systemctl edit <unit>` (drop-in) или `systemctl edit --full <unit>` (полная копия).

## Шаг 2. systemctl

```sh
systemctl status <unit>
systemctl start <unit>
systemctl stop <unit>
systemctl restart <unit>
systemctl reload <unit>
systemctl enable --now <unit>
systemctl disable <unit>
systemctl mask <unit>
systemctl unmask <unit>
systemctl daemon-reload
systemctl reset-failed <unit>
```

| Команда | Когда нужна |
|---|---|
| `systemctl cat <unit>` | Показать юнит и все его drop-in |
| `systemctl show <unit> -p ActiveState,SubState,MainPID,Result,ExecMainStatus` | Машинное состояние и код выхода |
| `systemctl list-units --type=service --state=failed` | Упавшие службы |
| `systemctl list-unit-files --state=enabled` | Что включено в автозагрузку |
| `systemctl list-timers --all` | Все таймеры и следующие запуски |
| `systemctl list-sockets` | Сокеты и их службы |
| `systemctl list-dependencies <unit>` | Зависимости (с `--reverse` — кто зависит от юнита) |
| `systemctl is-active`, `is-enabled`, `is-failed <unit>` | Проверки для скриптов |
| `systemctl try-restart`, `reload-or-restart <unit>` | Перезапуск с учётом состояния |
| `systemctl kill -s HUP <unit>` | Отправить сигнал процессам службы |
| `systemctl set-property <unit> MemoryMax=512M` | Изменить лимит на лету; с `--runtime` — только до перезагрузки |

- `daemon-reload` нужен после изменения файлов юнитов и drop-in; перезапуск службы не читает новые определения сам по себе.
- `enable` создаёт символические ссылки в каталоге `.wants/` целевого юнита из `[Install]`. Для таймера включай таймер (`enable --now foo.timer`), а не службу.
- `mask` сильнее `disable`: юнит нельзя запустить ни вручную, ни как зависимость. `unmask` возвращает возможность запуска.
- `reset-failed` сбрасывает счётчик неудачных запусков (`StartLimitBurst`), иначе после серии падений служба не запустится.
- Пользовательские службы: `systemctl --user ...`, `loginctl enable-linger <user>`, чтобы они работали без активного входа.

## Шаг 3. Журнал journalctl

```sh
journalctl -u <unit>
journalctl -u <unit> -f
journalctl -u <unit> -b
journalctl -u <unit> -b -1
journalctl -u <unit> --since "2026-01-01 10:00" --until "2026-01-01 11:00"
journalctl -u <unit> -p err
journalctl -k -b
journalctl -b -p err --no-pager -n 200
journalctl -n 100 -e
journalctl -x -u <unit>
journalctl -o short-precise -u <unit>
journalctl -g 'pattern' -u <unit>
journalctl _PID=1234
journalctl --disk-usage
```

- `-u` — по юниту, `-k` — сообщения ядра, `-b` — текущая загрузка (`-b -1` — предыдущая), `-p` — до уровня включительно (`emerg`, `alert`, `crit`, `err`, `warning`, `notice`, `info`, `debug`), `-f` — следить в реальном времени, `-n` — последние строки, `-e` — сразу к концу, `-x` — пояснения к сообщениям, `-o` — формат (`short-precise`, `json`, `cat`), `-g` — поиск по тексту сообщения.
- Журнал по умолчанию может быть только в памяти (`/run/log/journal`) и теряться при перезагрузке. Для постоянного хранения создай `/var/log/journal` или задай `Storage=persistent` в `/etc/systemd/journald.conf`, затем `systemctl restart systemd-journald`. Проверь `journalctl --disk-usage`.
- Очистка: `journalctl --vacuum-size=500M`, `journalctl --vacuum-time=30d`, `journalctl --vacuum-files=10`. Настрой лимиты в `journald.conf` (`SystemMaxUse=`, `MaxRetentionSec=`), а не только ручной vacuum.
- Проверка целостности: `journalctl --verify`. Чужой журнал с машины: `journalctl -D /path/to/journal --merge`.
- Сообщения службы с `StandardOutput=journal` попадают в журнал; если в юните `StandardOutput=null` или файл, ищи вывод там.

## Шаг 4. Drop-in файлы

```sh
sudo systemctl edit <unit>
# создаётся /etc/systemd/system/<unit>.d/override.conf
sudo systemctl edit --full <unit>
sudo systemctl revert <unit>
systemctl cat <unit>
```

- `systemctl edit` создаёт drop-in в `/etc/systemd/system/<unit>.d/override.conf` и применяет его поверх основного файла. Несколько drop-in применяются по порядку имён.
- Списки (например, `ExecStart=`, `Environment=`) дополняются: чтобы заменить значение, сначала сбрось его пустым присваиванием.

```ini
# /etc/systemd/system/myapp.service.d/override.conf
[Service]
ExecStart=
ExecStart=/usr/local/bin/myapp --config /etc/myapp/config.yaml
Environment=MYAPP_ENV=production
```

- После правки: `systemctl daemon-reload`, затем `systemctl restart <unit>`. Проверь итог через `systemctl cat <unit>`.
- `systemctl revert <unit>` удаляет все drop-in и возвращает файл пакета (или твою полную копию, если она была).
- Не копируй весь юнит ради одной строки: drop-in переживает обновления пакета.

## Шаг 5. Зависимости и порядок запуска

```ini
[Unit]
Description=My application
After=network-online.target postgresql.service
Wants=network-online.target
Requires=postgresql.service
BindsTo=postgresql.service
Conflicts=old-app.service
```

| Директива | Смысл |
|---|---|
| `After=`, `Before=` | Только порядок запуска, сами по себе не запускают и не останавливают |
| `Wants=` | Мягкая зависимость: попытаться запустить, но не падать при её сбое |
| `Requires=` | Жёсткая зависимость: если зависимость не стартовала или остановлена, юнит тоже останавливается |
| `BindsTo=` | Ещё жёстче: остановка зависимости останавливает юнит |
| `PartOf=` | Остановка и перезапуск родителя распространяется на юнит |
| `Conflicts=` | Взаимоисключающие юниты |
| `Requisite=` | Проверяет, что зависимость уже запущена, но не запускает её |

- Типичная пара — `Requires=` вместе с `After=`: служба запустится после зависимости и завершится с ошибкой, если её нет. Без `After=` зависимости стартуют параллельно.
- `network-online.target` имеет смысл только с ожиданием сети (`NetworkManager-wait-online.service` или `systemd-networkd-wait-online.service`); для приложений, которым нужен лишь сетевой стек, достаточно `network.target`.
- `systemctl list-dependencies --reverse <unit>` показывает, кто зависит от юнита; `systemd-analyze critical-chain <unit>` — цепочку запуска с временами.

### Типы служб и перезапуск

```ini
[Service]
Type=simple
ExecStart=/usr/local/bin/myapp
Restart=on-failure
RestartSec=2s
TimeoutStartSec=30s

[Unit]
StartLimitIntervalSec=60s
StartLimitBurst=5

[Install]
WantedBy=multi-user.target
```

- `Type=simple` — процесс сразу считается запущенным (по умолчанию), `exec` — после `execve`, `forking` — родитель завершается, нужен `PIDFile=`, `oneshot` — для коротких задач (часто с `RemainAfterExit=yes`), `notify` — служба сообщает о готовности через `sd_notify`, `dbus` — через шину.
- `Restart=on-failure` перезапускает при ненулевом коде выхода, сигнале или таймауте; `always` — всегда, кроме `systemctl stop`. `RestartSec` задаёт паузу.
- `StartLimitIntervalSec` и `StartLimitBurst` живут в секции `[Unit]`, а не `[Service]`. После исчерпания лимита служба не запускается до `systemctl reset-failed`.
- `WantedBy=multi-user.target` в `[Install]` определяет, при включении какой цели стартует служба. Если служба должна запускаться только по таймеру, не включай её отдельно и не указывай `WantedBy=multi-user.target`.

## Шаг 6. Директивы изоляции (sandbox)

```ini
[Service]
# Файловая система
ProtectSystem=strict
ReadWritePaths=/var/lib/myapp /var/log/myapp
ProtectHome=true
PrivateTmp=true
PrivateDevices=true
InaccessiblePaths=/root

# Привилегии и ядро
NoNewPrivileges=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectKernelLogs=true
ProtectControlGroups=true
ProtectClock=true
ProtectHostname=true
RestrictRealtime=true
RestrictSUIDSGID=true
LockPersonality=true
RestrictNamespaces=true

# Сеть и системные вызовы
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
SystemCallArchitectures=native
SystemCallFilter=@system-service
CapabilityBoundingSet=
AmbientCapabilities=

# Идентификатор и файлы
DynamicUser=true
UMask=0077
```

- `ProtectSystem=strict` делает всю файловую систему доступной только для чтения, кроме `/dev`, `/proc`, `/sys` и явно разрешённых `ReadWritePaths=`. `ProtectSystem=full` оставляет запись в `/etc`, `/var`, `/home`; `ProtectSystem=true` — только чтение `/usr`, `/boot`, `/efi`.
- `ProtectHome=true` скрывает `/home`, `/root` и `/run/user`; `read-only` делает их только для чтения.
- `PrivateTmp=true` даёт службе собственные `/tmp` и `/var/tmp` (tmpfs), изолированные от хоста. `PrivateDevices=true` убирает доступ к большинству устройств.
- `NoNewPrivileges=true` запрещает повышение привилегий через setuid-бинарники и файловые capabilities. Ломает службы, которые вызывают `sudo` или полагаются на setuid.
- `RestrictAddressFamilies=` ограничивает семейства сокетов; для службы без сети — `none`, для локальной — `AF_UNIX`.
- `CapabilityBoundingSet=` (пустое значение) убирает все capabilities. Если службе нужно привязаться к порту < 1024, задай `AmbientCapabilities=CAP_NET_BIND_SERVICE` и `CapabilityBoundingSet=CAP_NET_BIND_SERVICE`.
- `SystemCallFilter=@system-service` разрешает типовые системные вызовы службы; `~@privileged @resources` — исключает группы. Начинай с журнала, а не с `SystemCallFilter=~@all`.
- `DynamicUser=true` создаёт временного пользователя на время работы службы; служба не должна требовать постоянного UID. Для записи состояния используй `StateDirectory=`, `CacheDirectory=` и `LogsDirectory=`.
- `MemoryDenyWriteExecute=true` ломает JIT (JVM, Node.js, .NET, LuaJIT); включай только после проверки.
- Проверка и оценка: `systemd-analyze verify <unit>`, `systemd-analyze security <unit>`. Готовый образец drop-in — в [`assets/sandbox-dropin.conf`](../assets/sandbox-dropin.conf).

## Шаг 7. Таймеры против cron

```ini
# /etc/systemd/system/backup.service
[Unit]
Description=Backup

[Service]
Type=oneshot
ExecStart=/usr/local/bin/backup.sh
```

```ini
# /etc/systemd/system/backup.timer
[Unit]
Description=Backup daily

[Timer]
OnCalendar=*-*-* 03:00:00
Persistent=true
RandomizedDelaySec=15min
AccuracySec=1min

[Install]
WantedBy=timers.target
```

```sh
systemctl enable --now backup.timer
systemctl list-timers --all
systemd-analyze calendar "daily"
systemd-analyze calendar "Mon..Fri 09:00"
journalctl -u backup.timer -u backup.service -b
```

- `OnCalendar=` задаёт расписание в формате календаря systemd (`daily`, `weekly`, `*-*-* 03:00:00`, `Mon..Fri 09:00`, `*:0/15` — каждые 15 минут). Проверяй выражение через `systemd-analyze calendar`, прежде чем включать таймер.
- `Persistent=true` запускает пропущенный запуск после включения машины; `RandomizedDelaySec=` разносит одновременные задания; `AccuracySec=` задаёт допустимый разброс.
- `OnBootSec=`, `OnUnitActiveSec=`, `OnStartupSec=` — запуск относительно событий, а не календаря.
- Таймеры дают журнал, зависимости, лимиты ресурсов и sandbox-директивы, догоняют пропущенные запуски и логируют код выхода. Cron остаётся уместным для простых пользовательских задач и в системах без systemd.
- Если служба должна запускаться только по таймеру, не включай службу (`enable`) и не добавляй ей `WantedBy=multi-user.target`.
- Не редактируй crontab-файлы, если задача уже перенесена в таймер: два расписания будут дублировать запуск.

## Шаг 8. systemd-analyze

```sh
systemd-analyze time
systemd-analyze blame
systemd-analyze blame | head -20
systemd-analyze critical-chain
systemd-analyze critical-chain <unit>
systemd-analyze verify /etc/systemd/system/<unit>
systemd-analyze security <unit>
systemd-analyze security --no-pager
systemd-analyze dump
systemd-analyze plot > /tmp/boot.svg
```

- `time` — общее время загрузки ядра, initramfs и пользовательского пространства.
- `blame` — юниты с самым долгим запуском; `critical-chain` — цепочка, определяющая общее время загрузки. Долгий юнит вне цепочки не влияет на время загрузки.
- `verify` проверяет синтаксис, пути `ExecStart`, зависимости и предупреждает о неизвестных директивах. Указывай путь к файлу юнита.
- `security` оценивает экспозицию юнита и предлагает директивы усиления; оценка ниже 5 — повод разобраться с sandbox-настройками.
- `dump` печатает внутреннее состояние менеджера, удобно для отчётов; `plot` рисует график загрузки.

## Шаг 9. Отладка падений юнитов

Порядок:

1. `systemctl status <unit>` — состояние, код выхода, последние строки журнала, `Result=`.
2. `systemctl show <unit> -p ExecMainStatus,ExecMainCode,Result,NRestarts,ActiveEnterTimestamp`.
3. `journalctl -u <unit> -b --no-pager -n 200`, `journalctl -u <unit> -b -p err`, `journalctl -b -p err`.
4. `systemctl cat <unit>` — итоговое определение с drop-in.
5. `systemd-analyze verify /etc/systemd/system/<unit>`.
6. `systemctl reset-failed <unit>` перед повторным запуском, если сработал `StartLimitBurst`.

Типовые причины:

| Признак | Причина |
|---|---|
| `status=203/EXEC` | Не найден или не исполняем `ExecStart`; проверь путь и права |
| `status=200/CHDIR` | Недоступен `WorkingDirectory=` |
| `status=226/NAMESPACE` | Ошибка монтирования или `ProtectSystem`/`ReadWritePaths` |
| `status=209/STDOUT` | Ошибка `StandardOutput`/`StandardError` |
| `Result=exit-code` | Служба завершилась с ненулевым кодом; смотри её вывод в журнале |
| `Result=timeout` | Не уложилась в `TimeoutStartSec` или `TimeoutStopSec` |
| `Result=signal` | Убита сигналом; проверь `dmesg -T` и `journalctl -k` на OOM-killer |
| `Result=oom-kill` | Службу убил OOM-killer; проверь `MemoryMax` и `dmesg` |
| `Result=resources` | Не хватило ресурсов для запуска (память, лимиты, процессы) |
| `Result=start-limit-hit` | Исчерпан `StartLimitBurst`; устрани причину и выполни `systemctl reset-failed` |
| `Permission denied` в журнале | `User=`, `ProtectSystem=strict` без `ReadWritePaths=`, AppArmor/SELinux |
| `Failed to load environment files` | Отсутствует `EnvironmentFile=` или неверный синтаксис |

- `Environment=`/`EnvironmentFile=` в drop-in помогут добавить отладочные переменные без правки юнита пакета.
- Проверить команду в изоляции: `systemd-run --unit=test --property=User=<user> <command>` или `systemd-run --scope --property=MemoryMax=256M <command>`.
- Core-дампы: `coredumpctl list`, `coredumpctl info <PID>`, `coredumpctl debug <PID>` (если работает `systemd-coredump`).
- Для отладки самого systemd: `systemd.log_level=debug` в `/proc/cmdline` или `SYSTEMD_LOG_LEVEL=debug`, затем `journalctl -b -u systemd-*`.
- Если служба падает при старте, проверь её вручную от того же пользователя и с тем же рабочим каталогом: `sudo -u <user> env -i /path/to/binary`.
- Не отключай `ProtectSystem`, `NoNewPrivileges` и `PrivateTmp` ради обхода ошибки: добавь точечный `ReadWritePaths=` или `Environment=`.

## Проверка результата

- `systemctl is-active <unit>`, `systemctl is-enabled <unit>`, `systemctl list-units --failed` пуст.
- `systemd-analyze verify <unit>` не выдаёт предупреждений, `systemd-analyze security <unit>` показывает ожидаемую оценку.
- `journalctl -u <unit> -b -p err` не содержит новых ошибок после перезапуска.
- `systemctl list-timers --all` показывает корректное следующее срабатывание таймера.
- После перезагрузки `systemctl list-units --failed` и `journalctl -b -p err` подтверждают, что служба стартует штатно.
