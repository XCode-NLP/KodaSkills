# Диагностика и разбор проблем

Руководство по разбору типовых системных проблем Linux: высокая нагрузка, нехватка памяти и OOM, переполнение диска и inode, процессы в D-state, дедлоки, ошибки ввода-вывода, сетевые сбои, медленная загрузка, сбор диагностики и формат отчёта. Смежные материалы: [ресурсы и cgroups](processes-memory-cgroups.md), [трассировка](tracing-observability.md), [systemd](systemd.md), [безопасность](security.md).

## Шаг 1. Общий порядок разбора

1. **Зафиксируй симптом и время начала:** что не работает, с какого момента, воспроизводится ли.
2. **Узнай, что менялось:** `journalctl --since "1 hour ago" -p err`, история пакетов (`/var/log/apt/history.log`, `dnf history`, `rpm -qa --last | head`), изменения конфигураций, недавние перезагрузки (`last reboot`, `uptime`).
3. **Проверь ресурсы:** `free -h`, `df -h`, `df -i`, `uptime`, `iostat -xz 1`, `cat /proc/pressure/*`.
4. **Проверь службы и журналы:** `systemctl list-units --failed`, `journalctl -b -p err`, `dmesg -T | tail -100`.
5. **Углубляйся по конкретной подсистеме:** используй разделы ниже и [трассировку](tracing-observability.md).
6. **Не перезагружай вслепую:** перезагрузка скрывает причину и уничтожает улики. Сохрани `dmesg -T`, `journalctl -b`, состояние служб, `ps`, `df`, `free` до действий.

## Шаг 2. Высокая нагрузка

```sh
uptime
nproc
top -b -n1 | head -20
ps -eo pid,ppid,stat,%cpu,%mem,etime,cmd --sort=-%cpu | head -20
ps -eo state,pid,ppid,wchan:30,cmd | awk '$1 ~ /^[DR]/'
pidstat -u -w -t 1 5
cat /proc/pressure/cpu
cat /proc/pressure/io
cat /proc/loadavg
perf top
```

- Сравни load average с `nproc`. Если load высокий, а CPU свободен — смотри D-state и ввод-вывод.
- `top -H` и `ps -eLo` показывают потоки: один поток на 100% при простое ядер — частая картина у однопоточных обработчиков и сборщиков мусора.
- Высокий `sy` и `si` при низком `us` — проверь системные вызовы (`strace -c`), переключения контекста (`pidstat -w`), `softirq` (`cat /proc/softirqs`) и сеть (`ss -s`, `nstat -az`).
- `perf top` показывает функцию, в которой тратится CPU; `perf record -g -p <PID> -- sleep 10` и `perf report` дают профиль со стеками.
- Проверь, не сработал ли `systemd-oomd` или OOM-killer: `journalctl -k | grep -i oom`, `journalctl -u systemd-oomd -b`.
- `st` в `top`/`vmstat` на виртуальной машине — нагрузка от гипервизора; проверь её на стороне хоста.
- После выявления процесса проверь его cgroup-лимиты: `systemctl show <unit> -p MemoryMax,CPUQuotaPerSecUSec`, `systemd-cgtop`.

## Шаг 3. Нехватка памяти и OOM

```sh
free -h
grep -E 'MemTotal|MemAvailable|MemFree|Cached|SReclaimable|Slab|SwapTotal|SwapFree|CommitLimit|Committed_AS' /proc/meminfo
dmesg -T | grep -iE 'out of memory|oom-kill|killed process'
journalctl -k -b | grep -iE 'oom|out of memory'
ps -eo pid,user,rss,vsz,pmem,comm --sort=-rss | head -20
cat /proc/pressure/memory
cat /proc/<PID>/smaps_rollup
cat /proc/<PID>/oom_score
cat /proc/<PID>/oom_score_adj
systemd-cgtop
systemctl show <unit> -p MemoryMax,MemoryHigh,MemoryCurrent
```

- В `free` смотри на `available`: если он близок к нулю и растёт `si`/`so` в `vmstat 1`, система испытывает нехватку памяти.
- `Committed_AS` против `CommitLimit` показывает, насколько близко исчерпан лимит обязательств при `vm.overcommit_memory=2`.
- В `dmesg` ищи строки `Out of memory: Killed process <PID> (<имя>)` и `oom-kill:constraint=...`. Запись указывает, кто был убит и какой cgroup/узел NUMA был задействован.
- `smaps_rollup` даёт `Rss`, `Pss` (пропорциональная память, важна для процессов с общей памятью) и `Swap`.
- Причины: утечка, нет лимитов у службы, всплеск кэша, `vm.overcommit_memory=1`, `vm.max_map_count`, фрагментация, THP. Решения: `MemoryMax`/`MemoryHigh`, убрать утечку, настроить swap, скорректировать `max_map_count` (см. [ресурсы и cgroups](processes-memory-cgroups.md)).
- Не отключай OOM-killer и не ставь `vm.panic_on_oom=1` на рабочем сервере без плана: паника ядра остановит все службы.

## Шаг 4. Переполнение диска и inode

```sh
df -h
df -i
df -hT
findmnt
du -xh --max-depth=1 / 2>/dev/null | sort -h | tail -20
du -xh /var 2>/dev/null | sort -h | tail -20
lsof +L1
lsof | grep deleted
journalctl --disk-usage
ls -la /var/log
ls -la /tmp /var/tmp
```

- `df -h` показывает место, `df -i` — inode. Свободное место при исчерпании inode не помогает: ищи каталоги с множеством мелких файлов (сессии, кэш, очереди почты).
- Удалённый, но открытый файл продолжает занимать место: `lsof +L1` и `lsof | grep deleted`. Перезапусти держащий процесс или очисти его состояние.
- Частые места: `/var/log` (журналы), `/var/cache/apt/archives`, `/var/lib/docker/overlay2`, `/var/lib/containers`, `/tmp`, `/var/tmp`, `/var/lib/systemd/coredump`, дампы БД.
- Журналы: `journalctl --disk-usage`, `journalctl --vacuum-size=500M`, настрой `SystemMaxUse=` в `journald.conf`; для файловых журналов проверь `logrotate` (`logrotate -d /etc/logrotate.conf`).
- Если ФС перешла в режим только для чтения после ошибки (`dmesg -T | grep -i 'remounting filesystem read-only'`), сначала разберись с ошибкой диска и ФС, затем `fsck` на размонтированной ФС.
- Не удаляй файлы в `/var/lib` наугад: останови службу и используй штатные средства очистки.

## Шаг 5. Процессы в D-state и зависшие задачи

```sh
ps -eo state,pid,ppid,wchan:32,cmd | awk '$1 ~ /D/'
cat /proc/<PID>/stack
cat /proc/<PID>/wchan
cat /proc/<PID>/syscall
cat /proc/<PID>/io
dmesg -T | grep -iE 'hung_task|blocked for more than|task .* blocked'
sysctl kernel.hung_task_timeout_secs
mount | grep -E 'nfs|cifs|fuse'
```

- Процесс в состоянии `D` (uninterruptible sleep) ждёт завершения системного вызова в ядре; его нельзя убить даже `kill -9`, пока вызов не вернётся.
- `wchan` показывает функцию ядра, в которой висит процесс; `/proc/<PID>/stack` (только root) — стек вызовов ядра.
- `hung_task` в `dmesg` означает, что задача не завершилась за `kernel.hung_task_timeout_secs` (обычно 120 секунд); в сообщении виден стек.
- Типовые причины: недоступный NFS/CIFS-сервер (монтирование с `hard`), сбой диска или контроллера, проблема драйвера или ФС, переполненная очередь запросов, зависший SAN/LUN.
- Для NFS: `nfsstat`, `mount | grep nfs`, проверь доступность сервера с другой машины. `umount -l` (lazy) отвязывает точку монтирования, но не завершает зависший ввод-вывод; `umount -f` помогает не всегда. Не перезагружай узел с жёстким NFS-монтированием без оценки риска.
- Для диска: `dmesg -T | grep -iE 'I/O error|ata|nvme|timeout|resetting'`, `smartctl -a /dev/<dev>`, `cat /proc/mdstat`, `zpool status`.
- Если процесс в D-state на ФС, чинить нужно причину (диск, сеть, драйвер), а не процесс.

## Шаг 6. Дедлоки и зависания ядра

```sh
cat /proc/sys/kernel/sysrq
echo t | sudo tee /proc/sysrq-trigger    # дамп состояния всех задач
echo w | sudo tee /proc/sysrq-trigger    # задачи в D-state
echo l | sudo tee /proc/sysrq-trigger    # стек всех CPU
dmesg -T | grep -iE 'deadlock|circular|lockdep|BUG:|WARNING:'
cat /proc/lockdep_stats 2>/dev/null
cat /proc/<PID>/stack
```

- SysRq через `/proc/sysrq-trigger` работает при `kernel.sysrq` с разрешёнными битами; список команд и битов — в [документации ядра](https://docs.kernel.org/admin-guide/sysrq.html). `echo c` вызывает краш ядра и нужен только для отладки kdump на стенде.
- `lockdep` (`CONFIG_LOCKDEP`, `CONFIG_PROVE_LOCKING`) пишет в `dmesg` сообщения `possible circular locking dependency`. Состояние видно по `cat /proc/lockdep_stats` и сообщениям в журнале.
- Дедлок приложения: `gdb -p <PID>` и `thread apply all bt` (или `pstack <PID>`), `jstack <PID>` для JVM, `py-spy dump --pid <PID>` для Python, `perf trace -e futex -p <PID>` для блокировок на futex.
- `perf lock` показывает конкуренцию за блокировки ядра; `perf sched` — задержки планировщика.
- Зависание всей системы: сохрани вывод `dmesg`, `echo t > /proc/sysrq-trigger` (если система ещё отвечает), настрой kdump (`crashkernel=`, `kdump.service`) до инцидента.
- Не перезагружай машину, пока не сохранил дампы: после перезагрузки следы дедлока в памяти пропадут.

## Шаг 7. Ошибки ввода-вывода, fsck и SMART

```sh
dmesg -T | grep -iE 'I/O error|Buffer I/O|EXT4-fs error|XFS|btrfs|ata[0-9]|nvme|timeout|offline'
journalctl -k -b -p err
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL,SERIAL
blkid
smartctl -H /dev/sda
smartctl -a /dev/sda
smartctl -t short /dev/sda
smartctl -l selftest /dev/sda
nvme smart-log /dev/nvme0
nvme error-log /dev/nvme0
cat /proc/mdstat
mdadm --detail /dev/md0
zpool status
btrfs scrub status /
```

- `smartctl -H` показывает итог самодиагностики (`PASSED`/`FAILED`), `-a` — атрибуты (`Reallocated_Sector_Ct`, `Pending_Sector_Ct`, `Offline_Uncorrectable`, `Media_Wearout_Indicator`), `-l selftest` — историю тестов. Пакет `smartmontools`.
- Рост переназначенных и ожидающих секторов, ошибки в логе устройств — признак умирающего диска: планируй замену и резервное копирование.
- `fsck` запускай только на размонтированной ФС. Для корня — загрузись в аварийный режим (`rescue.target`) или с загрузочного образа. Сначала читающая проверка: `fsck -n /dev/sda1` (ext4: `e2fsck -n`), затем интерактивное исправление. Автоматическое `-y` может разрушить данные, если проблема серьёзная.
- Для XFS: `xfs_repair` только на размонтированной ФС; для Btrfs: `btrfs check --readonly`, затем `btrfs scrub`.
- `dmesg` с `EXT4-fs error` или `XFS ... corruption` требует сохранения вывода, резервной копии данных и проверки диска до дальнейшей работы.
- `fsck` на загруженной ФС не делай даже «на всякий случай»: это повреждение данных.

## Шаг 8. Сетевые проблемы

```sh
ip -br addr
ip route
ip route get 8.8.8.8
ip -s link
ip neigh
ss -tulpn
ss -s
ss -tnp state established
ss -tnp state time-wait | wc -l
ping -c 3 <шлюз>
traceroute -n <адрес>
mtr -n -c 10 <адрес>
ethtool <интерфейс>
ethtool -i <интерфейс>
ethtool -S <интерфейс> | grep -iE 'err|drop'
ethtool -k <интерфейс>
nft list ruleset
iptables -S
iptables -t nat -L -n -v
ufw status verbose
firewall-cmd --list-all
conntrack -S
nstat -az | grep -iE 'drop|error'
resolvectl status
```

- `ip route get` показывает, через какой интерфейс и шлюз пойдёт пакет; `ip neigh` — ARP/ND-таблицу.
- `ss -s` и `ss -tnp state time-wait | wc -l` помогают при исчерпании локальных портов и таблиц соединений. Переполнение `conntrack` (`conntrack -S`, `nf_conntrack: table full`) вызывает отбрасывание пакетов.
- `ethtool -S` показывает счётчики ошибок и отбрасываний на драйвере и железе; `ethtool -k` — offloads (если проблемы с checksum/TSO, проверь их).
- Фаервол: `nft list ruleset` (nftables), `iptables -S` (iptables), `ufw status verbose` (Ubuntu), `firewall-cmd --list-all` (firewalld). Помни, что `iptables-nft` и `nft` могут показывать разные вещи, а правила могут быть в другой таблице (`nat`, `mangle`).
- `resolvectl status` показывает DNS по интерфейсам при systemd-resolved; `cat /etc/resolv.conf` — итоговый резолвер.
- Пакеты: `tcpdump -nn -i any port <порт> -c 50`, отбрасывания: `dropwatch -l kas`, `nstat -az`.
- Сетевые пространства имён, `ip netns` и `nsenter` — в [пространствах имён](namespaces-containers.md); общие сетевые проверки и TLS — в [koda-devops](../../koda-devops/references/common.md).

## Шаг 9. Медленная загрузка

```sh
systemd-analyze time
systemd-analyze blame
systemd-analyze blame | head -20
systemd-analyze critical-chain
journalctl -b -p err
journalctl -b -u systemd-fsck* -u systemd-remount-fs.service
dmesg -T | grep -iE 'timeout|failed|error'
cat /etc/fstab
```

- `systemd-analyze blame` показывает долгие юниты, `critical-chain` — цепочку, реально влияющую на время загрузки.
- Частые причины: `NetworkManager-wait-online.service` (ожидание сети), `systemd-fsck` на большом разделе, недоступная запись в `/etc/fstab` (лечится `nofail` и `x-systemd.device-timeout=`), долгий `initramfs`, сервисы с `TimeoutStartSec`.
- В `/etc/fstab` для сетевых и необязательных ФС указывай `nofail`, `_netdev` и таймаут, чтобы загрузка не ждала бесконечно.
- Ошибки загрузки ищи в `journalctl -b -p err` и `dmesg -T`; если система загружается в аварийный режим, проверь `systemctl --failed` и `journalctl -b`.

## Шаг 10. Сбор диагностики

```sh
# RHEL, Fedora, Rocky, Alma и Debian/Ubuntu с пакетом sos
sudo sos report --batch --verify
# SUSE
sudo supportconfig
# Ручной набор
uname -a > report.txt
cat /etc/os-release >> report.txt
lscpu >> report.txt
free -h >> report.txt
df -hT >> report.txt
df -i >> report.txt
lsblk >> report.txt
ip -br addr >> report.txt
ss -s >> report.txt
dmesg -T >> report.txt
journalctl -b -p err --no-pager >> report.txt
systemctl list-units --failed --no-pager >> report.txt
sysctl -a >> report.txt
lsmod >> report.txt
```

- `sos report` (пакет `sos`; на старых системах `sosreport`) собирает журналы, конфигурации и состояние подсистем в архив. `supportconfig` — штатный инструмент SUSE. Оба требуют root.
- **Перед отправкой просмотри архив:** в него могут попасть ключи, пароли, конфигурации с секретами, дампы. Удаляй лишнее (`sos clean` или ручная правка) и передавай только по защищённому каналу.
- Ручной набор полезен, когда `sos` недоступен; сохраняй вывод команд с указанием времени и машины.
- Скрипт [`scripts/collect-linux-info.sh`](../scripts/collect-linux-info.sh) собирает базовый набор сведений только на чтение и пишет отчёт в файл с правами `600`.

## Шаг 11. Формат отчёта

1. **Симптом и время:** что сломалось, когда началось, воспроизводится ли.
2. **Окружение:** дистрибутив, версия ядра, виртуализация, ключевые пакеты и конфигурации.
3. **Что проверено:** команды и их вывод (кратко, с ключевыми строками), время запуска.
4. **Находки:** факт, доказательство (файл, строка, вывод команды), влияние.
5. **Причина или гипотеза:** отделяй подтверждённое от предположений; если причина не найдена, перечисли проверенные версии и что осталось проверить.
6. **Действия:** что изменено, кем, как проверить; что не сделано и почему.
7. **Что проверить не удалось:** отсутствие прав, доступа к машине, инструментов, окна для нагрузки.

Не выдавай отсутствие находок за безопасность: если проверка не выполнялась, так и напиши.

## Проверка результата

- Симптом устранён и подтверждён повторной проверкой (нагрузка, доступность службы, свободное место).
- Причина зафиксирована с доказательством, а не «помогло перезагрузить».
- Изменения не затронули несвязанные службы; `systemctl list-units --failed` и `journalctl -b -p err` не содержат новых ошибок.
- Временные файлы, дампы и трассировки удалены, доступ к отчёту ограничен.
