# Загрузка, ядро и sysctl

Руководство по этапам загрузки Linux, параметрам ядра, initramfs, обновлению и откату ядра, а также по постоянной и временной настройке ядра через `sysctl` и лимиты `ulimit`. Смежные материалы: [модули и драйверы](modules-drivers.md), [systemd](systemd.md), [диагностика](diagnostics.md), [безопасность](security.md).

## Шаг 1. Определи систему и режим загрузки

```sh
uname -a
uname -r
cat /etc/os-release
cat /proc/cmdline
[ -d /sys/firmware/efi ] && echo UEFI || echo BIOS
bootctl status 2>/dev/null || true
efibootmgr -v 2>/dev/null || true
ls -1 /boot
```

- `uname -r` — версия работающего ядра. Номер ветки (например, `6.8` в `6.8.0-45-generic`) нужен для сверки с поддержкой дистрибутива.
- `/etc/os-release` (`ID`, `VERSION_ID`, `PRETTY_NAME`) определяет пакетный менеджер и расположение конфигурации загрузчика.
- `[ -d /sys/firmware/efi ]` различает UEFI и legacy BIOS. От этого зависят команды установки загрузчика и файлы конфигурации GRUB.
- Проверь, какой загрузчик используется: GRUB2 (`/boot/grub/grub.cfg` или `/boot/grub2/grub.cfg`), systemd-boot (`/boot/loader/loader.conf`), U-Boot (встраиваемые системы).

## Шаг 2. Понимай этапы загрузки

| Этап | Что происходит | Где смотреть |
|---|---|---|
| Прошивка | BIOS/UEFI инициализирует железо, выбирает загрузочный носитель | `efibootmgr -v`, меню UEFI |
| Загрузчик | GRUB2 или systemd-boot читает конфигурацию, передаёт ядру командную строку и initramfs | `/boot/grub/grub.cfg`, `/boot/loader/entries/*.conf` |
| Ядро | Монтирует встроенный в образ initramfs, загружает драйверы и модули | `dmesg -T`, `journalctl -k -b` |
| initramfs | Находит корневую ФС, собирает md/LVM/LUKS, монтирует корень и передаёт управление | `lsinitramfs`/`lsinitrd`, `journalctl -k -b` |
| init | Запускает `systemd` (PID 1) и цели (`basic.target`, `multi-user.target`) | `systemctl list-units --failed`, `systemd-analyze blame` |
| Пользовательское пространство | Службы, сессии, вход | `journalctl -b`, `systemd-analyze critical-chain` |

Ошибки загрузки ищи в `journalctl -k -b`, `dmesg -T`, `journalctl -b -p err`. Если система не загрузилась, используй параметры `systemd.unit=rescue.target`, `rd.break` (только для initramfs) или загрузку с загрузочного образа (live).

## Шаг 3. Параметры ядра

Ядро получает командную строку от загрузчика; действующую строку показывает `cat /proc/cmdline`. В `dmesg` строка видна как `Kernel command line:`. Неизвестный параметр ядро обычно игнорирует молча, поэтому опечатку легко не заметить — проверяй действующее значение в `/proc/cmdline` или `/sys/module/.../parameters/`.

### GRUB2

```sh
# Debian и Ubuntu
sudoedit /etc/default/grub
# GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
# GRUB_CMDLINE_LINUX=""
sudo update-grub
# или: sudo grub-mkconfig -o /boot/grub/grub.cfg

# RHEL, Fedora, Rocky, Alma (BIOS и UEFI)
sudo grub2-mkconfig -o /boot/grub2/grub.cfg
# на UEFI путь может быть /boot/efi/EFI/<id>/grub.cfg
sudo grubby --update-kernel=ALL --args="console=ttyS0,115200n8"
sudo grubby --info=ALL
```

- `GRUB_CMDLINE_LINUX` — параметры для обычной и восстановительной загрузки, `GRUB_CMDLINE_LINUX_DEFAULT` — только для пункта по умолчанию. Общие параметры, нужные для отладки и восстановления, добавляй в `GRUB_CMDLINE_LINUX`.
- Временный параметр можно ввести в меню GRUB клавишей `e` — он действует до следующей перезагрузки и удобен для проверки перед постоянной записью.
- `grub-reboot <entry>` выбирает пункт только на следующую загрузку, `grub-set-default <entry>` меняет пункт по умолчанию. Просмотр: `grep -E 'menuentry|submenu' /boot/grub/grub.cfg`.
- На RHEL-подобных системах `grubby --args` обновляет конфигурацию и для новых ядер; после ручной правки `grub.cfg` его перезапишет обновление ядра.

### systemd-boot

Параметры задаются в `/boot/loader/entries/<id>.conf` строкой `options`, а значения по умолчанию — в `/boot/loader/loader.conf`. После установки нового ядра проверь, что запись появилась (`bootctl list`) и загрузчик обновлён (`bootctl update`).

### Часто используемые параметры

| Параметр | Назначение |
|---|---|
| `root=`, `rootfstype=` | Корневая ФС; обычно задаётся загрузчиком |
| `ro`, `rw` | Первоначальный режим монтирования корня |
| `quiet`, `loglevel=` | Объём сообщений в консоль; для отладки убери `quiet` и добавь `loglevel=7` |
| `console=ttyS0,115200n8` | Вывод на последовательную консоль |
| `nomodeset` | Не загружать видеодрайверы KMS (диагностика проблем с видео) |
| `resume=`, `resume_offset=` | Устройство и смещение для гибернации (swap) |
| `panic=`, `oops=panic` | Перезагрузка при панике ядра; на проде задавай осознанно |
| `systemd.unit=rescue.target` | Загрузка в аварийный режим |
| `systemd.log_level=debug`, `systemd.setenv=VAR=value` | Отладка systemd |
| `iommu=pt`, `intel_iommu=on`, `amd_iommu=on` | IOMMU и проброс устройств |
| `mitigations=off`, `nokaslr` | Отключают защиту от атак по сторонним каналам; только для отладки на стенде |
| `audit=1`, `audit_backlog_limit=` | Включает аудит на ранней загрузке |

Полный перечень параметров — в [документации ядра](https://docs.kernel.org/admin-guide/kernel-parameters.html). Не копируй параметры из чужих конфигураций без понимания эффекта.

## Шаг 4. initramfs

initramfs — временный образ с модулями и скриптами, нужный, чтобы смонтировать корень. Пересобирай его после изменения драйверов диска и ФС, настройки LUKS/LVM/md, `resume`, `modprobe.d` и при добавлении модулей, которые нужны до монтирования корня.

```sh
# Debian и Ubuntu
sudo update-initramfs -u -k "$(uname -r)"
sudo update-initramfs -u -k all
lsinitramfs "/boot/initrd.img-$(uname -r)" | head

# RHEL, Fedora, Rocky, Alma
sudo dracut -f --kver "$(uname -r)"
sudo dracut -f --regenerate-all
lsinitrd "/boot/initramfs-$(uname -r).img" | head

# Arch Linux
sudo mkinitcpio -P
```

- Конфигурация: `/etc/initramfs-tools/` (Debian), `/etc/dracut.conf.d/*.conf` (RHEL), `/etc/mkinitcpio.conf` (Arch).
- Для проверки содержимого образа используй `lsinitrd`/`lsinitramfs`, для параметров сборки — `dracut --help` и файлы в `/etc/dracut.conf.d/`.
- После смены ядра пакетный менеджер обычно сам собирает initramfs. Если сборка упала, не перезагружайся: сначала исправь ошибку и пересобери образ, иначе система не найдёт корень.
- Для восстановления доступа к системе образ initramfs нужен с модулями диска, ФС, LUKS и сети (если корень по сети).

## Шаг 5. Версии ядра, пакеты, обновление и откат

### Инвентаризация

```sh
uname -r
cat /proc/version
ls -1 /boot/vmlinuz-* /boot/initrd.img-* 2>/dev/null
dpkg -l 'linux-image-*' 'linux-headers-*' 2>/dev/null | grep '^ii'
rpm -qa 'kernel*' 2>/dev/null
dnf list installed 'kernel*' 2>/dev/null
zypper se -si kernel 2>/dev/null
dkms status 2>/dev/null
```

- Debian и Ubuntu: метапакет `linux-image-amd64` или `linux-generic` тянет последнее ядро; `apt list --upgradable`.
- RHEL-подобные: пакет `kernel` (и `kernel-core`, `kernel-modules`); обновления безопасности — `dnf updateinfo list security`, `dnf check-update --security`.
- SUSE: `zypper list-updates`, `zypper patch-check`.
- Заголовки `linux-headers-$(uname -r)` (Debian) или `kernel-devel` (RHEL) нужны для сборки внешних модулей; после обновления ядра их тоже нужно установить.
- Перед обновлением проверь свободное место в `/boot` (`df -h /boot`): старые образы ядра и initramfs занимают десятки мегабайт каждый.

### Обновление

```sh
sudo apt update && sudo apt install --only-upgrade linux-image-amd64 linux-headers-amd64
sudo dnf upgrade kernel
sudo zypper update kernel-default
```

- Новое ядро активируется только после перезагрузки. Проверь, что запись появилась в загрузчике (`grep -c 'vmlinuz-' /boot/grub/grub.cfg`) и что пункт по умолчанию указывает на новое ядро.
- После перезагрузки сверь `uname -r` с установленной версией. Если осталось старое ядро — разбирайся с загрузчиком или выбором пункта в меню.
- `kexec -l /boot/vmlinuz-<version> --initrd=... --reuse-cmdline` и `kexec -e` позволяют перезагрузиться в новое ядро без прохождения прошивки. Это не замена обычной перезагрузке и не подходит для смены железа или проблем с initramfs.

### Сборка ядра из исходников

```sh
cp /boot/config-"$(uname -r)" .config
make olddefconfig
make -j"$(nproc)"
sudo make modules_install
sudo make install
sudo update-initramfs -u -k "$(make -s kernelrelease)"
# RHEL: sudo dracut -f --kver "$(make -s kernelrelease)"
```

- Убедись, что `make modules_install` и `make install` ставят модули и образ в те каталоги, откуда их берёт загрузчик (`/lib/modules/$(uname -r)` и `/boot`).
- Задавай уникальный `CONFIG_LOCALVERSION`, чтобы не перезаписать пакетное ядро.
- Внешний модуль: `make -C /lib/modules/$(uname -r)/build M="$PWD" modules`, установка через `dkms` предпочтительнее ручной.
- Проверь `dkms status`: модули, собранные под старое ядро, не загрузятся на новом.

### Откат

1. Не удаляй предыдущее рабочее ядро и его заголовки, пока новое не проверено (как минимум одна успешная загрузка и проверка служб).
2. Загрузиться в старое ядро можно из меню GRUB (клавиша `Esc`/`Shift` при загрузке, затем выбор пункта `Advanced options`). На постоянной основе — `grub-reboot` или `grub-set-default`.
3. Если старое ядро удалено: установи пакет нужной версии из кэша пакетного менеджера или снимка/архива репозитория, затем пересобери initramfs.
4. Зафиксируй рабочую версию: `apt-mark hold linux-image-amd64 linux-headers-amd64` (Debian/Ubuntu) или `dnf versionlock add kernel` (RHEL). Не забудь снять удержание после исправления.
5. Если сломан загрузчик: `grub-install` (BIOS/UEFI) и `update-grub`, проверь `efibootmgr -v`; в аварийной ситуации — chroot с загрузочного образа (см. [пространства имён и контейнеры](namespaces-containers.md)).
6. Не отключай Secure Boot и проверку подписи модулей ради загрузки наспех собранного ядра на рабочей машине: это ослабление защиты, а не исправление.

## Шаг 6. sysctl: временные и постоянные изменения

### Чтение и временное изменение

```sh
sysctl vm.swappiness
sysctl -a | grep '^vm\.'
cat /proc/sys/vm/swappiness

sudo sysctl -w vm.swappiness=10
echo 10 | sudo tee /proc/sys/vm/swappiness
```

Изменение через `sysctl -w` или запись в `/proc/sys` действует до перезагрузки и теряется после неё. Для проверки эффекта это удобно, для постоянной настройки — нет.

### Постоянная настройка

```sh
sudoedit /etc/sysctl.d/99-local.conf
# vm.swappiness = 10
# kernel.pid_max = 4194304
sudo sysctl --system
sysctl -n vm.swappiness
```

Порядок применения (`systemd-sysctl` и `sysctl --system`):

1. Каталоги `/etc/sysctl.d/`, `/run/sysctl.d/`, `/usr/local/lib/sysctl.d/`, `/usr/lib/sysctl.d/`; файлы только с суффиксом `.conf`.
2. Файлы сортируются по имени в лексикографическом порядке независимо от каталога. При совпадении имени приоритет у `/etc`, затем `/run`, `/usr/local/lib`, `/usr/lib`. При дублировании ключа побеждает файл с лексикографически большим именем.
3. `/etc/sysctl.conf` читает последним `sysctl --system` из procps; `systemd-sysctl` при загрузке этот файл не читает. Не полагайся на него — держи настройки в `/etc/sysctl.d/`.

Правила:

- Не редактируй `/etc/sysctl.conf`, если система использует `/etc/sysctl.d/`: дублирующие ключи в разных файлах дают непредсказуемый итог. Выбери одно место — предпочтительно `/etc/sysctl.d/99-local.conf`.
- Имя файла задаёт порядок применения. Настройки, которые должны победить, клади в файл с большим номером (`99-`).
- `sysctl -p /etc/sysctl.d/99-local.conf` применяет один файл, `sysctl --system` — все. Ошибка в одном файле не отменяет остальные, но проверь вывод на сообщения `cannot stat`/`permission denied`.
- Запись через `/etc/sysctl.d/` применяется при загрузке службой `systemd-sysctl.service`. Проверь `systemctl status systemd-sysctl` и `journalctl -u systemd-sysctl -b`.
- Параметры модулей, которые загружаются позже (например, `net.bridge.*` для `br_netfilter`), `systemd-sysctl` при загрузке не применит. Загрузи модуль через `/etc/modules-load.d/` или настрой параметр udev-правилом.

### Параметры, которые чаще всего нужны

| Ключ | Смысл и типовые значения |
|---|---|
| `vm.swappiness` | Агрессивность вытеснения анонимных страниц в swap; по умолчанию обычно 60, диапазон 0–200. Для БД часто 1–10 |
| `vm.overcommit_memory` | 0 — эвристика, 1 — разрешать всегда, 2 — запрещать сверх `CommitLimit`. Подробнее в [руководстве по ресурсам](processes-memory-cgroups.md) |
| `vm.max_map_count` | Максимум областей памяти процесса; нужен для БД, JVM и игр |
| `kernel.pid_max` | Максимум PID; проверяй, не приближается ли к нему `/proc/sys/kernel/ns_last_pid` |
| `fs.file-max` | Системный предел файловых дескрипторов (не путать с `ulimit -n`) |
| `fs.inotify.max_user_watches` | Лимит наблюдений inotify; частый предел для IDE и сборщиков |
| `net.core.somaxconn` | Длина очереди входящих соединений сокета |
| `net.ipv4.ip_local_port_range` | Диапазон временных портов |
| `kernel.kptr_restrict`, `kernel.dmesg_restrict`, `kernel.yama.ptrace_scope` | Защитные параметры, см. [безопасность](security.md) |
| `kernel.unprivileged_bpf_disabled`, `kernel.perf_event_paranoid` | Доступ к трассировке для непривилегированных пользователей |
| `kernel.modules_disabled` | Запрет загрузки модулей после установки; необратимо до перезагрузки |

Проверяй, какие параметры существуют в конкретном ядре: запись в `/etc/sysctl.d/` для отсутствующего ключа даёт предупреждение при `sysctl --system` и ничего не делает.

## Шаг 7. ulimit и limits.conf

```sh
ulimit -a
ulimit -n
ulimit -Hn
ulimit -Sn
cat /proc/$$/limits
cat /proc/<PID>/limits
cat /proc/sys/fs/file-nr
```

- `ulimit` действует на текущую оболочку и её потомков; изменения в одной оболочке не влияют на уже запущенные процессы и на службы systemd.
- Мягкий лимит (`-Sn`) процесс может поднять сам до жёсткого; жёсткий (`-Hn`) поднимает только root. Указывать `-n` без `-S`/`-H` означает одновременную установку обоих.
- `cat /proc/<PID>/limits` показывает фактические лимиты конкретного процесса.

### PAM-конфигурация

```sh
sudoedit /etc/security/limits.conf
sudoedit /etc/security/limits.d/90-myapp.conf
# myapp  soft  nofile  65536
# myapp  hard  nofile  131072
# @devs  -     nproc   4096
```

- Формат: `<домен> <тип> <элемент> <значение>`. Домен — имя пользователя, `@группа` или `*`. Тип — `soft`, `hard` или `-` (оба).
- Правила применяются через PAM при входе (`login`, `su`, `sudo`, SSH-сессия). Они не применяются к службам systemd: для них используй `LimitNOFILE=`, `LimitNPROC=`, `LimitMEMLOCK=`, `LimitCORE=` в юните или `/etc/systemd/system.conf` и `systemd/user.conf` (`DefaultLimitNOFILE=`) с последующим `systemctl daemon-reload`.
- Пользовательские службы systemd (`systemctl --user`) берут лимиты из `user.conf`, а не из `limits.conf`.
- `fs.file-max` — общий системный предел; `fs.file-nr` показывает выделенные и максимальные значения. Увеличивай оба согласованно.

## Проверка результата

- `cat /proc/cmdline` совпадает с ожидаемой командной строкой после перезагрузки.
- `uname -r` соответствует новому ядру, `systemctl list-units --failed` пуст, `journalctl -b -p err` не содержит новых ошибок.
- `sysctl --system` завершается без предупреждений, `sysctl -n <ключ>` возвращает ожидаемое значение.
- `lsinitramfs` или `lsinitrd` подтверждают наличие нужных модулей в образе.
- `ulimit -a` и `cat /proc/<PID>/limits` показывают ожидаемые лимиты у пользователя и у службы.
