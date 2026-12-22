---
name: koda-linux
description: "Используй при работе с ядром и системным уровнем Linux: загрузка и параметры ядра, initramfs и sysctl, модули и драйверы, dmesg и журналы, procfs и sysfs, процессы, память и cgroups, systemd и юниты, desktop-файлы и ярлыки, пространства имён и контейнеры, eBPF, ftrace и perf, диагностика производительности и безопасность ядра."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [linux, ядро, systemd, desktop, безопасность]
---

# Ядро и системный уровень Linux

Навык покрывает ядро и системный уровень Linux: загрузку, модули, ресурсы, systemd, пространства имён, трассировку, диагностику и безопасность. Загружай только материалы по своей задаче. Смежные темы не дублируй: `koda-shell` и `bash-linting` — сценарии оболочки, `unix-cli-best-practices` — `grep`, `find` и `xargs`, `linux-troubleshooting` — общий порядок разбора сбоев, `koda-devops` — Docker Compose, Kubernetes, Nginx и сеть, `virtualization` — виртуальные машины и гипервизоры.

## Окружение

Сначала определи дистрибутив, версию ядра и доступные инструменты, не полагайся на память:

```sh
uname -a; cat /etc/os-release; systemctl --version
cat /proc/cmdline; id
command -v bpftool perf strace bpftrace auditctl
```

Зафиксируй пакетный менеджер (`apt`, `dnf`, `zypper`, `pacman`), семейство init, режим cgroups (`stat -fc %T /sys/fs/cgroup`), активный механизм мандатного контроля (`getenforce`, `aa-status`). Актуальные версии и уязвимости не бери из навыка: сверяй их с [kernel.org](https://www.kernel.org/), [docs.kernel.org](https://docs.kernel.org/), [systemd.io](https://systemd.io/), бюллетенями дистрибутива, NVD и CISA KEV.

## Загрузка, ядро и sysctl

Этапы загрузки, параметры ядра в `/proc/cmdline` и GRUB, initramfs (`dracut`, `update-initramfs`, `mkinitcpio`), обновление и откат ядра, `sysctl` и `ulimit` — в [руководстве по загрузке и ядру](references/boot-kernel.md). Правь параметры через `/etc/sysctl.d/` и не редактируй файлы пакетов в `/usr/lib`.

## Модули и драйверы

`lsmod`, `modinfo`, `modprobe`, `/etc/modules-load.d/` и `/etc/modprobe.d/`, встроенные и загружаемые модули, подпись и Secure Boot — в [руководстве по модулям](references/modules-drivers.md). Предпочитай `modprobe` прямому `insmod`; `blacklist` не запрещает явную загрузку.

## Процессы, память и ресурсы

`/proc` и `/sys`, `free`, `vmstat`, `iostat`, PSI, OOM-killer, swap, `overcommit_memory`, cgroups v1 и v2, `systemd-run --scope`, `nice` и `ionice` — в [руководстве по памяти и ресурсам](references/processes-memory-cgroups.md). Лимиты служб задавай через cgroups, а не только через `ulimit`.

## systemd

Юниты и `systemctl`, `journalctl`, drop-in файлы, зависимости, sandbox-директивы, таймеры против cron, `systemd-analyze` и разбор падений — в [руководстве по systemd](references/systemd.md). Правь через `systemctl edit`, а не файлы в `/usr/lib/systemd/system`.

## Desktop-файлы и ярлыки

Составление, установка и проверка файлов `.desktop`: каталоги `/usr/share/applications/`, `/usr/local/share/applications/` и `~/.local/share/applications/`, поля `Type`, `Name`, `Exec`, `Icon`, `Categories`, `MimeType`, подстановки `%f`/`%F`/`%u`/`%U`, дополнительные действия, иконки, автозапуск через `~/.config/autostart/`, `desktop-file-validate` и `update-desktop-database` — в [руководстве по desktop-файлам](references/desktop-entries.md). Пример: [example.desktop](assets/example.desktop). Не правь файлы пакетов в `/usr/share/applications/` и не запускай GUI-приложение от root.

## Пространства имён и контейнеры

Пространства имён (`pid`, `net`, `mnt`, `uts`, `ipc`, `user`, `cgroup`), `unshare`, `nsenter`, `lsns`, capabilities, seccomp, overlayfs, `chroot` против контейнера и взгляд на Docker и Podman со стороны ядра — в [руководстве по пространствам имён](references/namespaces-containers.md). Docker Compose, Kubernetes и Nginx смотри в навыке `koda-devops`.

## Наблюдаемость и трассировка

`strace`, `ltrace`, `perf`, `bpftrace` и `bpftool`, ftrace и `trace-cmd`, `dmesg -T -w`, `journalctl -k`, `ss`, `pidstat`, `lsof` — в [руководстве по трассировке](references/tracing-observability.md). Сначала оцени нагрузку и выбирай самый лёгкий инструмент.

## Диагностика и разбор проблем

Высокая нагрузка, OOM, переполнение диска и inode, D-state, дедлоки, ошибки ввода-вывода, сеть, `fsck`, `smartctl`, сбор отчёта — в [руководстве по диагностике](references/diagnostics.md). Симптомы общих сбоев также покрывают навыки `linux-troubleshooting` и `koda-devops`.

## Безопасность

Обновления ядра, защитные `sysctl`, минимальные capabilities, `auditd`, AppArmor и SELinux, Secure Boot, подпись модулей, IMA, `noexec` для `/tmp` и сверка уязвимостей — в [руководстве по безопасности](references/security.md). Режим по умолчанию — только чтение и отчёт: не меняй параметры ядра и службы без явного запроса.

## Проверка результата

Проверь изменение штатными средствами: `sysctl --system`, `systemctl daemon-reload`, `systemd-analyze verify`, `systemd-analyze security`, `modprobe -n -v`, `bash -n` для сценариев, `desktop-file-validate` для desktop-файлов. После перезагрузки сверь `uname -r`, `/proc/cmdline`, `systemctl list-units --failed` и `journalctl -b -p err`. В отчёте перечисли выполненные команды, изменения и то, что проверить не удалось. Шаблоны: [sysctl](assets/sysctl-hardening.conf), [drop-in sandbox](assets/sandbox-dropin.conf), [desktop-файл](assets/example.desktop), [сбор информации](scripts/collect-linux-info.sh).
