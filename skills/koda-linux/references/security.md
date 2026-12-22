# Безопасность ядра и системного уровня

Руководство по обновлению ядра, защитным `sysctl`, минимальным capabilities, запрету небезопасных модулей, `auditd`, AppArmor и SELinux, целостности загрузки, `noexec` для `/tmp` и сверке уязвимостей. Смежные материалы: [загрузка и ядро](boot-kernel.md), [модули и драйверы](modules-drivers.md), [пространства имён](namespaces-containers.md), [диагностика](diagnostics.md).

**Режим работы по умолчанию — только чтение и отчёт.** Не меняй `sysctl`, правила фаервола, политики мандатного контроля, наборы capabilities и состав пакетов без явного запроса пользователя «исправь», «обнови» или «примени». Любое изменение сначала проверяй на стенде и сохраняй исходные значения.

## Шаг 1. Инвентаризация

```sh
uname -a
cat /etc/os-release
cat /proc/cmdline
sysctl kernel.kptr_restrict kernel.dmesg_restrict kernel.yama.ptrace_scope
sysctl kernel.unprivileged_bpf_disabled kernel.perf_event_paranoid kernel.modules_disabled
sysctl net.ipv4.conf.all.rp_filter net.ipv4.tcp_syncookies
getenforce 2>/dev/null || true
aa-status 2>/dev/null | head -20
mokutil --sb-state 2>/dev/null
findmnt -no TARGET,OPTIONS /tmp /var/tmp /dev/shm 2>/dev/null
find / -xdev -perm -4000 -type f -ls 2>/dev/null
getcap -r / 2>/dev/null
systemctl status auditd --no-pager 2>/dev/null | head -5
```

Зафиксируй: дистрибутив и ветку поддержки, версию ядра, механизм мандатного контроля, состояние Secure Boot, подпись модулей, наличие `auditd`, опции монтирования временных каталогов, setuid-бинарники и файловые capabilities. Без этих фактов не делай выводов о безопасности.

## Шаг 2. Обновления ядра и перезагрузка

```sh
apt list --upgradable 2>/dev/null | grep -iE 'linux|kernel'
dnf updateinfo list security 2>/dev/null
zypper list-patches 2>/dev/null
uname -r
last reboot | head
```

- Сверяй ветку и срок поддержки с официальными источниками: бюллетени дистрибутива (Ubuntu USN, Debian DSA, Red Hat RHSA, SUSE), [kernel.org](https://www.kernel.org/), [NVD](https://nvd.nist.gov/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog).
- Установка нового пакета ядра **не** меняет работающее ядро: нужна перезагрузка. После неё проверь `uname -r`, `/proc/cmdline` и `systemctl list-units --failed`.
- Какие службы используют старые библиотеки: `needrestart -r l` (Debian/Ubuntu), `dnf needs-restarting -r` (RHEL/Fedora), `zypper ps -s` (SUSE). Перезапусти затронутые службы, а не только обнови пакеты.
- Не откладывай перезагрузку на неопределённый срок: планируй окно, проверь доступ к консоли/IPMI и откат (старое ядро в загрузчике).
- Livepatch (Ubuntu Livepatch, RHEL kpatch) закрывает часть уязвимостей без перезагрузки, но не заменяет её и не покрывает все исправления.
- Перед обновлением убедись, что `/boot` не переполнен и что initramfs и запись загрузчика для нового ядра созданы (см. [загрузка и ядро](boot-kernel.md)).

## Шаг 3. Защитные параметры sysctl

```ini
# /etc/sysctl.d/90-hardening.conf
kernel.kptr_restrict = 1
kernel.dmesg_restrict = 1
kernel.yama.ptrace_scope = 1
kernel.randomize_va_space = 2
kernel.perf_event_paranoid = 3
kernel.unprivileged_bpf_disabled = 1
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
fs.protected_fifos = 2
fs.protected_regular = 2
fs.suid_dumpable = 0
vm.mmap_min_addr = 65536

net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1
net.ipv4.tcp_syncookies = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0
net.ipv4.conf.all.log_martians = 1
net.ipv4.icmp_echo_ignore_broadcasts = 1
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_source_route = 0
```

| Параметр | Что делает | Замечания |
|---|---|---|
| `kernel.kptr_restrict` | Скрывает адреса ядра в `/proc/kallsyms` и подобных файлах: `1` — только для root, `2` — скрывает независимо от прав | Затрудняет отладку и работу `perf` с символами |
| `kernel.dmesg_restrict` | Запрещает `dmesg` непривилегированным пользователям | Проверь, не читают ли журнал ядра скрипты мониторинга |
| `kernel.yama.ptrace_scope` | `0` — ptrace разрешён всем, `1` — только потомкам (по умолчанию во многих дистрибутивах), `2` — только root с `CAP_SYS_PTRACE`, `3` — ptrace запрещён | Требует `CONFIG_SECURITY_YAMA`; ломает отладчики и `strace` чужих процессов |
| `kernel.randomize_va_space` | ASLR: `2` — полный | Не снижай на рабочей системе |
| `kernel.perf_event_paranoid` | Доступ к `perf` для непривилегированных: `3` — минимум | Затрудняет профилирование без root |
| `kernel.unprivileged_bpf_disabled` | `1` — запретить загрузку BPF непривилегированным, `2` — запретить и не давать включить до перезагрузки | Ломает rootless-инструменты трассировки |
| `net.ipv4.conf.all.rp_filter` | Проверка обратного пути (антиспуфинг): `1` — строгая, `2` — свободная | Строгий режим ломает асимметричную маршрутизацию; проверяй на роутерах и балансировщиках |
| `net.ipv4.tcp_syncookies` | Защита от SYN-флуда | Обычно включён по умолчанию |
| `fs.protected_*`, `fs.suid_dumpable`, `vm.mmap_min_addr` | Защита от атак через ссылки, дампы и отображение памяти по нулевому адресу | Значения по умолчанию в современных ядрах уже близки к безопасным; не снижай их |

Правила применения:

- Клади настройки в `/etc/sysctl.d/90-hardening.conf`, применяй `sysctl --system`, проверяй `sysctl -n <ключ>` и отсутствие предупреждений.
- Проверь, какие значения уже заданы другими файлами (`sysctl -a`, `grep -R . /etc/sysctl.d/ /usr/lib/sysctl.d/`), и не перекрывай их случайно.
- Не отключай существующие защиты, чтобы «заработало»: сначала пойми, какой параметр мешает, и ослабляй минимально.
- Отдельные параметры, которые стоит рассмотреть осознанно: `kernel.unprivileged_userns_clone=0` (Debian/Ubuntu; в новых версиях действует `kernel.apparmor_restrict_unprivileged_userns`), `kernel.kexec_load_disabled=1`, `kernel.modules_disabled=1` (необратимо до перезагрузки).

Готовый образец — в [`assets/sysctl-hardening.conf`](../assets/sysctl-hardening.conf).

## Шаг 4. Минимальные capabilities и привилегии

```sh
capsh --print
getpcaps <PID>
getcap -r / 2>/dev/null
grep -E '^Cap' /proc/<PID>/status
find / -xdev -perm -4000 -type f -ls 2>/dev/null
find / -xdev -perm -2000 -type f -ls 2>/dev/null
sudo -l
visudo -c
```

- Принцип наименьших привилегий: служба запускается от отдельного пользователя (`User=`, `Group=`, `DynamicUser=true`), с пустым `CapabilityBoundingSet=` и только нужными `AmbientCapabilities=`, с `NoNewPrivileges=true`.
- Заменяй setuid-бинарники файловыми capabilities, где это возможно: `setcap cap_net_bind_service=+ep /usr/local/bin/myserver`. Проверь, что ФС не смонтирована с `nosuid`.
- Не давай сервисным пользователям `sudo` и `NOPASSWD: ALL`; проверяй правила в `/etc/sudoers.d/` и валидируй через `visudo -c`.
- `cap_sys_admin`, `cap_sys_ptrace`, `cap_sys_module`, `cap_sys_rawio`, `cap_dac_override`, `cap_setuid` — почти root; не выдавай их без крайней необходимости.
- Проверяй capabilities в контейнерах: `docker inspect`, `--cap-drop=ALL --cap-add=...` (см. [пространства имён](namespaces-containers.md)).
- В systemd-юнитах используй `systemd-analyze security <unit>` для оценки экспозиции.

## Шаг 5. Запрет небезопасных модулей и файловых систем

```sh
sudoedit /etc/modprobe.d/99-blacklist.conf
# install cramfs /bin/false
# install freevxfs /bin/false
# install jffs2 /bin/false
# install hfs /bin/false
# install hfsplus /bin/false
# install udf /bin/false
sudo update-initramfs -u -k all    # Debian/Ubuntu
sudo dracut -f --regenerate-all    # RHEL
lsmod
modprobe -n -v cramfs
```

- `install <module> /bin/false` сильнее `blacklist`: `blacklist` не мешает явному `modprobe`.
- Отключай только те модули и ФС, которые точно не используются. `squashfs` нужен для snap-пакетов и AppImage, `fuse` — для множества служб, `udf` — для DVD, `vfat`/`exfat`/`ntfs` — для съёмных носителей. Проверь `lsmod` и `grep -R <fs> /etc/fstab` до запрета.
- После правки `modprobe.d` пересобери initramfs, если модуль может загружаться из него.
- `kernel.modules_disabled=1` после загрузки всего нужного — сильная, но необратимая мера; на сервере с обновлениями без перезагрузки она неудобна.
- Проверка подписи модулей и Secure Boot: `cat /sys/module/module/parameters/sig_enforce`, `modinfo -F signer <module>`, `mokutil --sb-state`, `dmesg -T | grep -iE 'module verification|required key'` (подробнее — в [модулях и драйверах](modules-drivers.md)).

## Шаг 6. auditd

```sh
systemctl status auditd
auditctl -l
auditctl -s
augenrules --load
ausearch -k passwd_change -i
ausearch -m avc -ts recent
ausearch -m USER_LOGIN -ts today -i
aureport --summary
aureport -au --summary
aureport -x --summary
```

Примеры правил в `/etc/audit/rules.d/90-local.rules`:

```text
-w /etc/passwd -p wa -k passwd_change
-w /etc/shadow -p wa -k shadow_change
-w /etc/sudoers -p wa -k sudoers
-w /etc/sudoers.d/ -p wa -k sudoers
-w /etc/ssh/sshd_config -p wa -k sshd
-w /var/log/ -p wa -k log_tamper
-a always,exit -F arch=b64 -S execve -F euid=0 -k root_exec
-a always,exit -F arch=b64 -S ptrace -k ptrace
```

- Правила кладут в `/etc/audit/rules.d/*.rules` и применяют `augenrules --load`; активные правила показывает `auditctl -l`, параметры буфера — `auditctl -s`.
- `-w <путь> -p wa` наблюдает за записью и атрибутами файла; `-k` задаёт ключ для поиска через `ausearch -k`.
- `ausearch -m avc` показывает отказы SELinux/AppArmor, `aureport --summary` — сводку по типам событий, `aureport -au` — аутентификацию.
- Не включай массовые правила на `execve`/`openat` без оценки объёма: журнал быстро разрастётся и нагрузит диск. Настрой `max_log_file`, `num_logs` и `space_left_action` в `/etc/audit/auditd.conf`.
- Проверь, что журнал аудита не попадает в общий журнал без защиты: права на `/var/log/audit/` и ротацию.

## Шаг 7. AppArmor и SELinux

```sh
aa-status 2>/dev/null | head -20
cat /sys/module/apparmor/parameters/enabled 2>/dev/null
getenforce 2>/dev/null
sestatus 2>/dev/null
cat /sys/fs/selinux/enforce 2>/dev/null
dmesg -T | grep -iE 'apparmor|selinux|avc'
journalctl -k | grep -iE 'apparmor|selinux|denied'
```

AppArmor (Ubuntu, SUSE и др.):

- Профили лежат в `/etc/apparmor.d/`, режимы — `enforce` и `complain`.
- `aa-status` — состояние профилей; `aa-enforce <профиль>`, `aa-complain <профиль>`, `aa-disable <профиль>`, `apparmor_parser -r /etc/apparmor.d/<профиль>` — перезагрузка профиля.
- Отказы ищи в `dmesg`/`journalctl -k` (`apparmor="DENIED"`) и в `ausearch -m avc`. Правильная реакция — добавить точечное правило, а не переводить профиль в `complain` навсегда.
- Учитывай, что в Ubuntu 24.04+ AppArmor ограничивает непривилегированные user namespaces (`kernel.apparmor_restrict_unprivileged_userns`); это влияет на rootless-контейнеры и некоторые инструменты.

SELinux (RHEL, Fedora, Rocky, Alma, SUSE):

- Режим: `getenforce` (`Enforcing`, `Permissive`, `Disabled`), `sestatus`; постоянная настройка — `/etc/selinux/config` (`SELINUX=`). `setenforce 0|1` меняет режим только до перезагрузки.
- Контексты: `ls -Z`, `ps -Z`, `id -Z`. Исправить контекст файла: `semanage fcontext -a -t httpd_sys_content_t "/path(/.*)?"` и `restorecon -Rv /path`. `chcon` временно, сбрасывается при `restorecon`.
- Порты: `semanage port -a -t http_port_t -p tcp 8080`, `semanage port -l | grep http_port_t`.
- Булевы значения: `semanage boolean -l`, `getsebool -a | grep httpd`, `setsebool -P httpd_can_network_connect on`.
- Отказы: `ausearch -m avc -ts recent`, `sealert -a /var/log/audit/audit.log` (пакет `setroubleshoot`), `journalctl -t audit`.
- Не переводи SELinux в `Permissive` как постоянное решение: определи, какой контекст, порт или булево значение нужно.

## Шаг 8. Целостность загрузки

```sh
mokutil --sb-state 2>/dev/null
bootctl status 2>/dev/null | head -20
dmesg -T | grep -iE 'secure boot|ima|lockdown'
cat /sys/module/module/parameters/sig_enforce 2>/dev/null
ls /sys/kernel/security/ima/ 2>/dev/null
cat /sys/kernel/security/ima/policy 2>/dev/null
cat /proc/cmdline | tr ' ' '\n' | grep -E 'ima|lockdown|module.sig_enforce'
```

- **Secure Boot** проверяет подписи загрузчика и ядра. `mokutil --sb-state` показывает состояние; `bootctl status` — состояние загрузчика systemd-boot. Сторонние модули при Secure Boot должны быть подписаны ключом из базы доверия или MOK (`mokutil --import`).
- **Подпись модулей:** `CONFIG_MODULE_SIG`, `module.sig_enforce=1` и `sig_enforce` не дают загрузить неподписанный модуль. Проверяй `modinfo -F signer` и `dmesg` при ошибках загрузки.
- **IMA** измеряет и/или проверяет целостность файлов. Включается параметром `ima_policy=` в `/proc/cmdline` (`tcb`, `appraise`), файлы доступны в `/sys/kernel/security/ima/` (`policy`, `ascii_runtime_measurements`). Включай только по согласованной политике: неправильная настройка ломает загрузку и запуск программ.
- **Lockdown** (`lockdown=confidentiality|integrity`) ограничивает доступ к памяти ядра и отладке; состояние видно в `/sys/kernel/security/lockdown`.
- Шифрование и целостность диска: LUKS/dm-crypt, `dm-verity` для read-only образов. Проверяй, что ключи не лежат в открытом виде в конфигурации и образах.
- Не отключай Secure Boot и не снимай проверку подписи модулей на рабочей машине ради одного драйвера: подпиши модуль.

## Шаг 9. Временные каталоги и noexec

```sh
findmnt -no TARGET,OPTIONS /tmp /var/tmp /dev/shm /home
mount | grep -E ' /tmp | /var/tmp | /dev/shm '
systemctl cat tmp.mount 2>/dev/null
grep -R -E ' /tmp | /var/tmp | /dev/shm ' /etc/fstab
```

- Для `/tmp`, `/var/tmp` и `/dev/shm` рекомендуются опции `nodev,nosuid,noexec`. Исключение — приложения, которым действительно нужно исполнять файлы оттуда; в systemd для них есть `PrivateTmp=true`, дающий собственный `/tmp`.
- Настройка: запись в `/etc/fstab` или drop-in для `tmp.mount` (`systemctl edit tmp.mount`). После изменения проверь `findmnt` и что службы не начали падать с `Permission denied`.
- `umask` для служб задаётся через `UMask=0077` или `UMask=0027` в юните; не делай файлы служб доступными для всех.
- Проверь права на файлы с секретами: `find /etc -type f -perm /o+r` не должен показывать ключи и конфигурации с паролями; исправляй `chmod`/`chown`.
- Убедись, что каталоги для временных файлов не являются общими точками записи для непривилегированных пользователей без `sticky bit` (`ls -ld /tmp /var/tmp /dev/shm` — должен быть `t`).

## Шаг 10. Сверка уязвимостей

Не используй фиксированные списки CVE из навыка: они устаревают. Для каждого компонента определи актуальную минимальную безопасную версию по первоисточнику.

| Компонент | Где проверять |
|---|---|
| Ядро Linux | [kernel.org](https://www.kernel.org/), [CVE-фид и статус](https://docs.kernel.org/process/cve.html), [стабильные ветки](https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git), бюллетени дистрибутива |
| Дистрибутив | Ubuntu USN и CVE Tracker, Debian Security Tracker и DSA, Red Hat CVE и RHSA, SUSE CVE |
| systemd | [systemd.io](https://systemd.io/), [GitHub Security Advisories](https://github.com/advisories), релизы systemd |
| Общие базы | [NVD](https://nvd.nist.gov/), [CVE.org](https://www.cve.org/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog), [OSV](https://osv.dev/) |
| Аудит конфигурации | `lynis audit system`, `oscap xccdf eval --profile <profile>`, `debsecan` (Debian), `rpm -q --changelog <пакет>` |

Правила сверки:

- Фиксируй идентификатор, затронутые диапазоны версий, условия эксплуатации, версию с исправлением и способ проверки.
- Если данные источников расходятся, приоритет — бюллетеню поставщика дистрибутива, и отметь это в отчёте.
- Различай «версия формально уязвима» и «уязвимость достижима»: проверь конфигурацию, наличие митигации и сетевую доступность.
- Не утверждай, что уязвимость подтверждена, пока не сопоставил её с фактической версией `uname -r`/`systemctl --version` и не проверил первоисточник.
- После обновления проверь, что работает новая версия: `uname -r` после перезагрузки, `systemctl --version`, перезапуск служб, использующих обновлённые библиотеки.

## Шаг 11. Формат отчёта аудита

1. **Область и ограничения:** какие машины и конфигурации проверены, к чему не было доступа.
2. **Инвентарь:** дистрибутив, версия ядра, systemd, механизм мандатного контроля, Secure Boot, подпись модулей, `auditd`.
3. **Таблица находок** (от `Critical` к `Low`): серьёзность и CVE/идентификатор, компонент и доказательство (файл, строка, вывод команды), сценарий эксплуатации, исправление, способ проверки после исправления.
4. **План действий:** приоритет 1 — обновления ядра и перезагрузка, приоритет 2 — защитные `sysctl`, capabilities и политики, приоритет 3 — аудит, `noexec`, отключение лишних модулей.

## Критерий завершения

Аудит завершён, когда:

- собраны фактические версии ядра и systemd и они сверены с официальными источниками;
- проверены защитные `sysctl`, capabilities, setuid-бинарники, опции временных каталогов и подпись модулей;
- проверены режимы и журналы AppArmor/SELinux, правила `auditd`;
- каждая находка подтверждена конкретной командой или файлом, а непроверенные области перечислены явно.
