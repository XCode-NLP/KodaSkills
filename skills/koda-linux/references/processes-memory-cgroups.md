# Процессы, память, cgroups и ресурсы

Руководство по наблюдению за процессами и ресурсами через `/proc` и `/sys`, анализу памяти и дискового ввода-вывода, OOM-killer, swap и overcommit, ограничениям через cgroups v1 и v2, а также приоритетам и привязке к ядрам. Смежные материалы: [диагностика](diagnostics.md), [трассировка](tracing-observability.md), [systemd](systemd.md).

## Шаг 1. Виртуальные файловые системы `/proc` и `/sys`

```sh
cat /proc/meminfo
cat /proc/cpuinfo
cat /proc/loadavg
cat /proc/stat
cat /proc/vmstat
cat /proc/diskstats
cat /proc/pressure/cpu
cat /proc/pressure/memory
cat /proc/pressure/io
```

| Файл | Что содержит | На что смотреть |
|---|---|---|
| `/proc/meminfo` | Память в килобайтах | `MemTotal`, `MemAvailable`, `MemFree`, `Buffers`, `Cached`, `SReclaimable`, `Slab`, `SwapTotal`, `SwapFree`, `CommitLimit`, `Committed_AS`, `Dirty`, `Writeback` |
| `/proc/cpuinfo` | Процессоры и флаги | модель, число ядер, флаги (`vmx`/`svm`, `aes`, `avx2`, `pti`) |
| `/proc/loadavg` | Средняя нагрузка и число задач | три значения load average, `running/total`, последний PID |
| `/proc/stat` | Счётчики CPU и прерываний | `cpu` по ядрам, `procs_running`, `procs_blocked` |
| `/proc/vmstat` | Счётчики виртуальной памяти ядра | `pgfault`, `pgmajfault`, `pgscan_*`, `pgsteal_*`, `oom_kill`, `compact_*` |
| `/proc/diskstats` | Счётчики дисковых устройств | чтения/записи, сектора, время в очереди |
| `/proc/pressure/*` | Pressure Stall Information (PSI) | строки `some` и `full`: `avg10`, `avg60`, `avg300` — доля времени ожидания, `total` — суммарно в микросекундах |

PSI показывает, сколько времени задачи простаивали в ожидании ресурса, а не только насколько ресурс загружен. Высокое `full` по памяти или вводу-выводу при невысокой утилизации — признак конкуренции за ресурс, а не его нехватки по объёму. Подробнее о формате и настройке порогов — в [документации ядра](https://docs.kernel.org/accounting/psi.html).

`/sys` даёт доступ к атрибутам устройств и подсистем:

```sh
ls /sys/block/<dev>/queue/           # scheduler, nr_requests, rotational
cat /sys/block/<dev>/queue/scheduler
cat /sys/kernel/mm/transparent_hugepage/enabled
ls /sys/devices/system/cpu/          # online, cpu*/cpufreq
ls /sys/fs/cgroup/                   # иерархия cgroups
```

Процессный каталог `/proc/<PID>/`:

```sh
cat /proc/<PID>/status       # State, Threads, VmRSS, CapEff, Seccomp
cat /proc/<PID>/limits
cat /proc/<PID>/oom_score
cat /proc/<PID>/oom_score_adj
cat /proc/<PID>/smaps_rollup
ls -l /proc/<PID>/fd
readlink /proc/<PID>/exe
tr '\0' ' ' < /proc/<PID>/cmdline
```

## Шаг 2. Память и нагрузка: базовые инструменты

```sh
free -h
free -m
vmstat 1
vmstat -s
vmstat -d
vmstat -m
```

- В `free` смотри на `available`, а не на `free`: ядро использует свободную память под кэш страниц и отдаёт её при необходимости. `buff/cache` — это в основном кэш, а не утечка.
- `vmstat 1` печатает колонки: `r` — готовые к выполнению задачи, `b` — заблокированные (обычно D-state), `si`/`so` — подкачка в swap и из него, `wa` — ожидание ввода-вывода, `st` — время, украденное гипервизором, `us`/`sy`/`id` — распределение CPU. Строка `b` больше нуля на постоянной основе — признак проблем с диском или блокировок.
- `vmstat -s` — сводка, `-d` — статистика дисков, `-m` — слэб-аллокатор.

## Шаг 3. Дисковый ввод-вывод и история

```sh
iostat -xz 1
iostat -m 1 5
mpstat -P ALL 1
sar -u 1 5
sar -r 1 5
sar -b 1 5
sar -d -p 1 5
sar -n DEV 1 5
```

- `iostat -xz` — расширенная статистика по устройствам: `%util` (занятость устройства), `await` (среднее время ожидания запроса), `r_await`/`w_await`, `aqu-sz` (средняя длина очереди; в старых версиях sysstat — `avgqu-sz`), `%iowait`. `%util` около 100 и растущий `await` означают насыщение устройства; при `%util` 100 на RAID и NVMe интерпретируй вместе с очередью и задержками.
- `mpstat -P ALL 1` — распределение по ядрам; один перегруженный поток при низкой общей нагрузке виден здесь.
- `sar` даёт историю: `-u` CPU, `-r` память, `-b` ввод-вывод, `-d` устройства, `-n DEV` сеть. Данные хранит `sysstat` в `/var/log/sysstat` (Debian/Ubuntu) или `/var/log/sa` (RHEL); проверь `systemctl status sysstat` и период сбора в `/etc/default/sysstat` или `/etc/sysconfig/sysstat`.
- `pidstat` — по процессам: `pidstat 1` (CPU), `pidstat -r 1` (память), `pidstat -d 1` (ввод-вывод), `pidstat -w 1` (переключения контекста), `pidstat -t 1` (потоки), `pidstat -p <PID> 1`.

## Шаг 4. OOM-killer

```sh
dmesg -T | grep -iE 'out of memory|oom-kill|killed process'
journalctl -k -b | grep -iE 'oom|out of memory'
cat /proc/<PID>/oom_score
cat /proc/<PID>/oom_score_adj
choom -p <PID>
systemctl status systemd-oomd 2>/dev/null
journalctl -u systemd-oomd -b 2>/dev/null
```

- Когда память исчерпана и освободить её нельзя, ядро вызывает OOM-killer и завершает процесс с наибольшим `oom_score`. В `dmesg` остаётся запись с именем, PID и объёмом памяти процесса.
- `oom_score` растёт с потреблением памяти. `oom_score_adj` (от -1000 до 1000) сдвигает выбор: `-1000` защищает процесс от OOM, положительное значение делает его жертвой вероятнее. `choom -p <PID> -n 500` (util-linux) или запись в `/proc/<PID>/oom_score_adj`; для службы systemd — `OOMScoreAdjust=`.
- `vm.panic_on_oom` (0 — убивать процесс, 1 — паниковать, 2 — паниковать при превышении лимита cgroup) на рабочем сервере обычно оставляй 0. `vm.oom_kill_allocating_task` заставляет убивать задачу, запросившую память, а не самую крупную.
- В cgroup v2 `memory.oom.group=1` заставляет убивать все процессы группы целиком, а не по одному. События OOM видны в `memory.events` (`oom`, `oom_kill`).
- `systemd-oomd` (есть в Ubuntu и Fedora) завершает службы и сессии по сигналам PSI; его решения ищи в `journalctl -u systemd-oomd`.
- Частые причины OOM: утечка памяти, отсутствие лимитов у службы, `vm.overcommit_memory=1` и большой `malloc`, `vm.max_map_count`, фрагментация, огромные страницы, swap отключён при пиковой нагрузке.

## Шаг 5. swap, overcommit и параметры памяти

```sh
swapon --show
cat /proc/swaps
sysctl vm.swappiness
sysctl vm.overcommit_memory
sysctl vm.overcommit_ratio
sysctl vm.max_map_count
grep -E 'CommitLimit|Committed_AS|MemAvailable' /proc/meminfo
cat /sys/kernel/mm/transparent_hugepage/enabled
```

- **swap.** `swapon --show` показывает активные устройства и файлы. `vm.swappiness` задаёт склонность к вытеснению анонимных страниц (обычно 60, допустимый диапазон до 200 в современных ядрах; 100 — примерно равный баланс между анонимными страницами и кэшем). Для СУБД часто снижают до 1–10, но полностью отключать swap на сервере с большим кэшем не всегда разумно: без swap OOM наступает раньше. `vm.vfs_cache_pressure` регулирует вытеснение кэша dentry/inode.
- **swap-файл:** `fallocate -l 4G /swapfile`, `chmod 600 /swapfile`, `mkswap /swapfile`, `swapon /swapfile`, запись в `/etc/fstab` с типом `swap`. Для гибернации нужен `resume=` (и `resume_offset=` для файла) в параметрах ядра.
- **overcommit.** `vm.overcommit_memory=0` — эвристика ядра (по умолчанию), `1` — разрешать выделение памяти без проверки (риск внезапного OOM), `2` — запрещать выделение сверх `CommitLimit` (его считают из swap и `vm.overcommit_ratio`). Режим 2 полезен на машинах с фиксированным набором служб, но ломает приложения, которые резервируют много виртуальной памяти заранее (JVM, Redis fork). Сравнивай `Committed_AS` с `CommitLimit` в `/proc/meminfo`.
- **`vm.max_map_count`** ограничивает число областей отображения памяти у процесса; увеличение нужно для СУБД, JVM, игровых серверов.
- **Огромные страницы.** `/sys/kernel/mm/transparent_hugepage/enabled` (`always`, `madvise`, `never`); `madvise` — разумный компромисс, `never` — для нагрузок с чувствительной задержкой. Статический пул: `vm.nr_hugepages`.

## Шаг 6. cgroups: версия и иерархия

```sh
stat -fc %T /sys/fs/cgroup
mount | grep cgroup
systemd-cgls
systemd-cgtop
cat /proc/self/cgroup
```

- `stat -fc %T /sys/fs/cgroup` возвращает `cgroup2fs` для единой иерархии v2 и `tmpfs` для v1 (или смешанного режима). На современных дистрибутивах по умолчанию cgroups v2.
- `systemd-cgls` показывает дерево групп, `systemd-cgtop` — потребление ресурсов в реальном времени (аналог `top` по группам). `cat /proc/<PID>/cgroup` показывает группу процесса.
- В cgroup v2 контроллеры (`memory`, `cpu`, `io`, `pids`, `cpuset`, `hugetlb`) включаются в родителе записью в `cgroup.subtree_control`; доступные контроллеры перечислены в `cgroup.controllers`. Узел, в котором есть процессы, не может передавать контроллеры потомкам, если в нём включены контроллеры (правило «нет внутренних процессов»). На практике группы для служб создаёт systemd, а ручное создание нужно для временных ограничений.

## Шаг 7. Ограничения в cgroups v2

Ключевые файлы в `/sys/fs/cgroup/<путь>/`:

| Файл | Назначение |
|---|---|
| `memory.max`, `memory.high`, `memory.low`, `memory.min` | Жёсткий лимит, мягкий лимит (throttle), защиты от вытеснения |
| `memory.current`, `memory.peak`, `memory.stat` | Текущее и пиковое потребление, детальная статистика |
| `memory.swap.max`, `memory.swap.current` | Лимит и потребление swap |
| `memory.events` | Счётчики событий: `high`, `max`, `oom`, `oom_kill` |
| `memory.pressure` | PSI по памяти внутри группы |
| `cpu.max` | Квота и период, например `50000 100000` — 50% одного CPU |
| `cpu.weight` | Вес при конкуренции (1–10000, по умолчанию 100) |
| `io.max` | Лимиты по устройству: `8:0 rbps=1048576 wbps=524288 riops=100 wiops=100` |
| `io.weight`, `io.stat`, `io.pressure` | Вес, статистика и PSI по вводу-выводу |
| `pids.max`, `pids.current` | Лимит и число процессов и потоков |
| `cpuset.cpus`, `cpuset.mems` | Привязка к ядрам и узлам NUMA |
| `cgroup.procs`, `cgroup.threads` | Процессы и потоки группы |

- `memory.max` — жёсткий предел: при попытке превысить его внутри группы запускается OOM. `memory.high` — мягкий: превышение включает throttling и вытеснение кэша, но не убивает процессы. Начинай с `memory.high` для защиты от всплесков, а `memory.max` ставь как аварийный предел.
- `cpu.max` задаёт квоту за период в микросекундах; `50000 100000` — половина ядра. Для многоядерных служб квота может быть больше периода.
- `io.max` действует только при включённом контроллере `io` и для конкретного устройства (`major:minor`, смотри `lsblk -o NAME,MAJ:MIN`).
- Лимит на процессы (`pids.max`) защищает от fork-бомб; он учитывает и потоки, а не только процессы.
- Изменения через запись в файлы применяются сразу, но без systemd их легко потерять при перезагрузке и трудно связать со службой. Предпочитай директивы юнитов.

### Проверка лимитов группы

```sh
systemctl show <unit> -p MemoryMax,MemoryHigh,MemoryCurrent,CPUQuotaPerSecUSec,TasksMax
cat /sys/fs/cgroup/system.slice/<unit>/memory.current
cat /sys/fs/cgroup/system.slice/<unit>/memory.events
systemd-cgls /system.slice/<unit>
```

### Ограничение разового запуска

```sh
systemd-run --scope -p MemoryMax=512M -p CPUQuota=50% ./heavy-task
systemd-run --scope -p MemoryHigh=256M -p TasksMax=64 --unit=heavy-task ./heavy-task
systemd-run --user --scope -p MemoryMax=1G ./build.sh
```

- `--scope` помещает уже запускаемую команду в отдельную группу без создания долгоживущего юнита; лимиты действуют на процесс и его потомков.
- `--unit=<имя>` задаёт имя временного юнита, `--user` работает в пользовательской сессии, `--slice=<имя>` помещает группу в срез.
- Без `--scope` `systemd-run` создаёт временную службу, которая переживёт завершение твоей оболочки; для долгих задач это предпочтительнее.
- Проверить лимиты запущенной группы: `systemctl show <unit> -p MemoryMax,MemoryCurrent`.

### Юнит-директивы systemd

```ini
[Service]
MemoryMax=1G
MemoryHigh=768M
MemorySwapMax=0
CPUQuota=150%
CPUWeight=200
IOWeight=100
IOReadBandwidthMax=/dev/sda 50M
TasksMax=512
AllowedCPUs=0-3
```

Полный список и семантику смотри в [systemd.resource-control](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html). Лимиты задавай через drop-in (`systemctl edit`), а не правкой файла пакета.

## Шаг 8. cgroups v1 (кратко)

В v1 у каждого контроллера своя иерархия: `/sys/fs/cgroup/memory/`, `/sys/fs/cgroup/cpu,cpuacct/`, `/sys/fs/cgroup/blkio/`, `/sys/fs/cgroup/pids/`.

| v1 | v2 |
|---|---|
| `memory.limit_in_bytes` | `memory.max` |
| `memory.usage_in_bytes` | `memory.current` |
| `cpu.cfs_quota_us`, `cpu.cfs_period_us` | `cpu.max` |
| `blkio.throttle.read_bps_device` | `io.max` |
| `pids.max` | `pids.max` |

Не создавай группы в v1 вручную при работающем systemd: он управляет иерархией сам. Если система загружена в смешанном режиме (`cgroup_no_v1=`), проверь, какие контроллеры где смонтированы (`mount | grep cgroup`), прежде чем искать файлы лимитов.

## Шаг 9. Приоритеты, ядра и NUMA

```sh
nice -n 10 ./job
renice -n 5 -p <PID>
ionice -p <PID>
ionice -c 2 -n 7 -p <PID>
ionice -c 3 ./backup.sh
taskset -pc <PID>
taskset -c 0-3 ./job
numactl --hardware
numactl --show
numactl --cpunodebind=0 --membind=0 ./job
lscpu
```

- `nice` меняет приоритет планировщика CFS: диапазон от -20 (наивысший) до 19 (низший). Понижение приоритета (положительное значение) доступно всем, повышение (отрицательное) требует `CAP_SYS_NICE`. `renice` меняет приоритет уже запущенного процесса.
- `ionice` работает с планировщиком ввода-вывода: класс `1` — realtime (осторожно), `2` — с уровнем 0–7 (best-effort), `3` — idle (только когда диск свободен). Эффект зависит от планировщика (`cat /sys/block/<dev>/queue/scheduler`): для `mq-deadline` и `none` классы ionice почти не влияют, поэтому для гарантированных лимитов используй `io.max`/`io.weight` cgroups.
- `taskset` задаёт маску ядер (`-c 0-3`, `-pc <PID>`), `numactl` — привязку к узлам NUMA и политику памяти (`--membind`, `--interleave`, `--localalloc`). Применяй при подтверждённой проблеме с NUMA или шумными соседями; для постоянной изоляции используй `isolcpus` или `cpuset.cpus` в cgroup.
- `lscpu` показывает NUMA-узлы, кэши и флаги; `numactl --hardware` — доступные узлы и их память.

## Проверка результата

- Показатели `free -h`, `/proc/pressure/*` и `vmstat 1` до и после изменения демонстрируют ожидаемый эффект.
- `systemctl show <unit> -p MemoryMax,MemoryCurrent` и `cat /sys/fs/cgroup/.../memory.events` подтверждают, что лимит применился и не вызывает постоянных `max`/`oom`.
- `iostat -xz 1` не показывает роста `await` и `%util` после изменения приоритетов.
- `cat /proc/<PID>/cgroup` и `systemd-cgls` показывают процесс в нужной группе.
- В отчёте укажи исходные значения, внесённые изменения и то, что проверить не удалось (например, поведение под пиковой нагрузкой).
