# Модули и драйверы ядра

Руководство по просмотру, загрузке и выгрузке модулей ядра, автозагрузке, параметрам модулей, чёрному списку, встроенным модулям и безопасности загрузки (подпись, Secure Boot). Смежные материалы: [загрузка и ядро](boot-kernel.md), [безопасность](security.md), [диагностика](diagnostics.md).

## Шаг 1. Просмотр модулей

```sh
lsmod
cat /proc/modules
modinfo <module>
modinfo -F filename <module>
modinfo -F signer <module>
modinfo -p <module>
```

- `lsmod` показывает загруженные модули, их размер и счётчик использования. Если счётчик больше нуля, модуль занят другим модулем или устройством и не выгрузится.
- `/proc/modules` содержит ту же информацию в машинном формате (имя, размер, использование, зависимости, состояние, адрес).
- `modinfo` печатает метаданные: `filename`, `description`, `license`, `author`, `vermagic`, `depends`, `signer`, `sig_key`. Параметр `-F` выводит одно поле.
- `modinfo -p <module>` перечисляет параметры модуля и их описание; `modinfo` работает без прав root.

## Шаг 2. Загрузка и выгрузка

```sh
sudo modprobe <module>
sudo modprobe -v <module>
sudo modprobe -n -v <module>
sudo modprobe -r <module>
```

- `modprobe` — основной инструмент: он учитывает зависимости (`depends`) и применяет параметры из `modprobe.d`.
- `modprobe -n -v` — пробный прогон: показывает, что будет загружено или выгружено, ничего не меняя. Используй его перед изменениями.
- `modprobe -r` выгружает модуль и неиспользуемые зависимости. Выгрузка занятого модуля завершается ошибкой `Resource temporarily unavailable` — останови использующие службы или устройства.
- `insmod` и `rmmod` работают с конкретным файлом `.ko` и не разрешают зависимости. Применяй их только для отладки собственного модуля, когда `modprobe` неприменим.
- Загрузка и выгрузка изменяют состояние ядра, поэтому нужны права root (`sudo`) или `CAP_SYS_MODULE`.

Проверка, что модуль загружен:

```sh
lsmod | grep -E '^<module>\b'
grep -w '<module>' /proc/modules
cat /sys/module/<module>/parameters/<param>
```

## Шаг 3. Автозагрузка

### Модули, которые нужно загружать при старте

```sh
sudoedit /etc/modules-load.d/90-local.conf
# kvm_intel
# nf_conntrack
```

- Каждый файл содержит одно имя модуля в строке; пустые строки и строки с `#` игнорируются.
- Файлы читает `systemd-modules-load.service`. Проверь `systemctl status systemd-modules-load` и `journalctl -u systemd-modules-load -b`; ошибка в имени модуля не ломает загрузку, но пишется в журнал.
- Если модуль нужен для монтирования корня (диск, ФС, LUKS), добавляй его также в initramfs (см. [загрузка и ядро](boot-kernel.md)).
- Не полагайся на автозагрузку по alias от udev, если модуль должен быть загружен до появления устройства: используй `/etc/modules-load.d/`.

### Параметры и чёрный список

```sh
sudoedit /etc/modprobe.d/90-local.conf
# options <module> <param>=<value>
# blacklist <module>
# install <module> /bin/false
```

- Файлы читаются из `/etc/modprobe.d/`, `/run/modprobe.d/`, `/usr/local/lib/modprobe.d/`, `/usr/lib/modprobe.d/` (и `/lib/modprobe.d/` на старых системах). Приоритет — как у `sysctl.d`: одноимённые файлы в `/etc` перекрывают остальные, порядок внутри каталога — по имени.
- `options <module> <param>=<value>` передаёт параметры при загрузке модуля. Несколько параметров — через пробел; для строковых значений используй кавычки.
- `blacklist <module>` запрещает автоматическую загрузку по alias (udev, оборудование), но **не** запрещает явный `modprobe <module>`. Для жёсткого запрета используй `install <module> /bin/false`: `modprobe` вместо загрузки выполнит команду, которая завершится с ошибкой.
- Альтернатива — `install <module> /bin/true`, если нужно, чтобы `modprobe` молча ничего не делал. Выбирай осознанно: `true` скрывает проблему, `false` даёт явную ошибку.
- После правки `modprobe.d` пересобери initramfs, если модуль может загружаться из него: `sudo update-initramfs -u -k "$(uname -r)"` (Debian/Ubuntu) или `sudo dracut -f --kver "$(uname -r)"` (RHEL).
- Проверка параметров: `cat /sys/module/<module>/parameters/<param>` — значение только для чтения или записи; изменение через `sysfs` не всегда поддерживается драйвером и обычно сбрасывается при перезагрузке модуля.

### depmod

```sh
sudo depmod -a
sudo depmod -a "$(uname -r)"
```

`depmod` пересобирает файлы зависимостей (`modules.dep`, `modules.alias`, `modules.symbols`) в `/lib/modules/<версия>/`. Обычно его запускает `modprobe`/`kmod` автоматически, а также пакетный менеджер. Вручную запускай после копирования собственного `.ko` в `/lib/modules/...` без `make modules_install`.

## Шаг 4. Встроенные и загружаемые модули

```sh
modinfo -F filename <module> 2>/dev/null || echo "встроен или отсутствует"
grep -E '^CONFIG_<OPTION>=|^# CONFIG_<OPTION> is not set' /boot/config-"$(uname -r)"
zcat /proc/config.gz 2>/dev/null | grep -E '^CONFIG_<OPTION>='
ls -1 "/lib/modules/$(uname -r)/kernel/"
find "/lib/modules/$(uname -r)" -name '*.ko*' | head
```

- В `/boot/config-$(uname -r)` (или `/proc/config.gz`, если включён `CONFIG_IKCONFIG_PROC`) значение `=y` означает, что код встроен в ядро, `=m` — собирается как модуль, `# ... is not set` — отключён.
- `modinfo -F filename` для встроенного модуля не возвращает путь (или команда завершается ошибкой). Не делай вывод только по наличию `/sys/module/<имя>`: каталог может существовать и для встроенного кода.
- Установленные модули лежат в `/lib/modules/$(uname -r)/kernel/<подсистема>/...`; сжатые файлы имеют расширение `.ko.xz` или `.ko.zst`.
- `lsmod` показывает только загруженные модули; встроенные в него не попадают.

## Шаг 5. Диагностика загрузки модулей

```sh
dmesg -T | grep -iE 'module|firmware|driver'
journalctl -k -b | grep -iE 'module|firmware'
lsmod
cat /proc/modules
```

Типовые сообщения и что они означают:

| Сообщение в `dmesg` | Причина и действие |
|---|---|
| `Unknown symbol in module` | Модуль не находит экспортируемый символ: не загружен зависимый модуль или ядро не соответствует модулю |
| `version magic '...' should be '...'` | Модуль собран под другую версию или конфигурацию ядра; пересобери под `uname -r` |
| `module verification failed: signature and/or required key missing` | Нет действительной подписи модуля; см. шаг 6 |
| `Loading of unsigned module is rejected` | Включён `sig_enforce`, неподписанный модуль не загружается |
| `firmware: failed to load <file>` | Нет файла прошивки в `/lib/firmware` или `/lib/firmware/updates`; установи пакет `linux-firmware` / `firmware-*` |
| `module is already loaded` | Модуль уже загружен; это не ошибка |
| `Module <name> is not available` / `not found` | Модуль отсутствует в `/lib/modules/$(uname -r)` или его запрещает `install ... /bin/false` |

Если модуль не грузится, проверь: существует ли файл (`modinfo -F filename`), совпадает ли `vermagic` с `uname -r`, загружены ли зависимости (`modprobe -n -v`), не мешает ли `modprobe.d`, есть ли права root.

## Шаг 6. Безопасность загрузки модулей

### Подпись модулей

```sh
cat /sys/module/module/parameters/sig_enforce 2>/dev/null
modinfo -F signer <module>
modinfo -F sig_key <module>
dmesg -T | grep -iE 'module verification|PKCS#7'
grep -E '^CONFIG_MODULE_SIG' /boot/config-"$(uname -r)"
```

- `CONFIG_MODULE_SIG` включает проверку подписи, `CONFIG_MODULE_SIG_FORCE` (или параметр `module.sig_enforce=1`) запрещает загрузку неподписанных модулей. Значение `sig_enforce` — `Y` или `N`.
- В ядре с `sig_enforce=Y` сторонний модуль должен быть подписан доверенным ключом. Для собственных и DKMS-модулей при Secure Boot ключ импортируют в MOK (`mokutil --import <key>.der`, подтверждение в меню MOK при перезагрузке) либо подписывают ключом, который уже входит в базу доверия ядра.
- `mokutil --sb-state` показывает состояние Secure Boot, `mokutil --list-enrolled` — зарегистрированные ключи MOK. Для DKMS на RHEL-подобных системах используй `kmodsign`/`update-secureboot-policy`, на Debian/Ubuntu — `/var/lib/shim-signed/mok/` и `update-secureboot-policy --enroll-key`.
- Не выключай Secure Boot и не добавляй `module.sig_enforce=0` на рабочей машине ради одного модуля без решения владельца системы. Правильное действие — подписать модуль.

### Ограничения и аудит

```sh
cat /proc/sys/kernel/modules_disabled
cat /proc/sys/kernel/unprivileged_bpf_disabled 2>/dev/null
find "/lib/modules/$(uname -r)" -name '*.ko*' -newer "/boot/vmlinuz-$(uname -r)" 2>/dev/null
dpkg -S <path-to-module.ko> 2>/dev/null || rpm -qf <path-to-module.ko> 2>/dev/null
dkms status
```

- `kernel.modules_disabled=1` (или запись в `/proc/sys/kernel/modules_disabled`) запрещает любую загрузку модулей после установки. Снять ограничение без перезагрузки нельзя. Включай только после того, как загружено всё нужное, иначе перестанут работать новые устройства.
- Модуль, файл которого не принадлежит ни одному пакету и который появился после обновления ядра, стоит проверить: путь, `modinfo -F signer`, `dkms status`, журнал установки пакетов.
- Ненужные модули (редкие ФС, экзотические драйверы) отключают через `install <module> /bin/false` в `/etc/modprobe.d/` (см. [безопасность](security.md)).
- Учти, что `blacklist` не защита: любой процесс с `CAP_SYS_MODULE` обойдёт его прямым `modprobe`.

## Проверка результата

- `lsmod` и `cat /sys/module/<module>/parameters/<param>` подтверждают загрузку с нужными параметрами.
- `modprobe -n -v <module>` не показывает неожиданных действий; после правки `modprobe.d` пересобран initramfs.
- `journalctl -u systemd-modules-load -b` и `dmesg -T` не содержат ошибок загрузки модулей и прошивок.
- `cat /sys/module/module/parameters/sig_enforce` и `mokutil --sb-state` соответствуют принятой политике.
- `systemctl reboot` и повторная проверка после перезагрузки подтверждают, что модуль и параметры применились.
