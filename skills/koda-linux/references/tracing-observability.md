# Наблюдаемость и трассировка

Руководство по `strace` и `ltrace`, `perf`, `bpftrace` и `bpftool`, ftrace и `trace-cmd`, `dmesg` и `journalctl -k`, `sysdig`, `tcpdump`, `dropwatch`, `ss`, `pidstat` и `lsof`, а также по анализу загрузки CPU и диска. Смежные материалы: [диагностика](diagnostics.md), [ресурсы и cgroups](processes-memory-cgroups.md), [systemd](systemd.md).

## Шаг 1. Выбери инструмент по задаче

| Вопрос | Инструмент |
|---|---|
| Какие системные вызовы делает процесс и сколько времени занимает каждый | `strace -c`, `strace -tt -T` |
| Кто открывает файлы, подключается к сети, запускает процессы | `strace -e trace=file`, `opensnoop`, `execsnoop` |
| Где тратится CPU в процессе или на хосте | `perf top`, `perf record`/`report`, `pidstat` |
| Кто и почему ждёт на блокировках и планировщике | `perf sched`, `runqlat`, `bpftrace`, `cat /proc/pressure/*` |
| Кто вызывает функцию ядра и как часто | `bpftrace`, ftrace (`function`), `perf probe` |
| Детальный путь вызова функции ядра с временами | `function_graph`, `trace-cmd` |
| Что пишет ядро | `dmesg -T`, `journalctl -k` |
| Сетевые соединения и сокеты | `ss`, `tcpdump`, `nstat`, `dropwatch` |
| Какие файлы открыты и кем | `lsof`, `fuser` |
| Кто ест диск | `iotop`, `pidstat -d`, `iostat -xz` |

Начинай с самого лёгкого инструмента, который даёт ответ, и переходи к тяжёлому трассированию только при необходимости. Любая трассировка замедляет систему и может раскрыть данные из памяти: включай её на короткое время и предупреждай владельца.

## Шаг 2. strace и ltrace

```sh
strace -p <PID>
strace -f -tt -T -p <PID>
strace -f -e trace=file -p <PID>
strace -f -e trace=network -p <PID>
strace -e trace=openat,read,write -s 256 ./prog
strace -c -p <PID>
strace -f -o /tmp/trace.log ./prog
strace -e signal=all -p <PID>
strace -y -p <PID>
ltrace -p <PID>
```

- `-f` — следить за дочерними процессами и потоками; без него `strace` пропускает работу, ушедшую в форк. `-tt` — время вызова, `-T` — длительность, `-r` — интервалы между вызовами, `-s` — длина строк, `-o` — запись в файл.
- `-e trace=file` — операции с файлами, `network` — сеть, `process` — процессы, `%memory` — память, `%signal` — сигналы. Можно перечислить конкретные вызовы: `-e trace=openat,connect,execve`.
- `-c` печатает сводку: сколько раз и сколько времени занял каждый вызов. Это самый дешёвый первый шаг при «тормозит процесс».
- `-y`/`-yy` показывают пути для файловых дескрипторов, `-e status=successful` или `-e status=failed` фильтруют по результату.
- Ограничения: `strace` замедляет процесс в разы. `kernel.yama.ptrace_scope=1` разрешает ptrace только родителю и root; для трассировки чужого процесса нужны `CAP_SYS_PTRACE` или ослабление `ptrace_scope` (см. [безопасность](security.md)). seccomp может запрещать `ptrace`.
- `ltrace` перехватывает библиотечные вызовы (`-c` — сводка, `-S` — системные вызовы). Он не работает для статически собранных программ и для Go/Rust без динамических библиотек; во многих дистрибутивах не установлен по умолчанию.

## Шаг 3. perf

```sh
perf stat -a sleep 5
perf stat -p <PID> sleep 5
perf stat -e cycles,instructions,cache-misses,branches,branch-misses ./prog
perf top
perf top -p <PID>
perf top -g
perf record -g -p <PID> -- sleep 10
perf record -F 99 -a -g -- sleep 30
perf report
perf report --stdio
perf annotate
perf script
perf trace -p <PID>
perf sched
perf list
cat /proc/sys/kernel/perf_event_paranoid
cat /proc/sys/kernel/kptr_restrict
```

- `perf stat` даёт счётчики и оценку `IPC`; `perf top` — профиль в реальном времени; `perf record`/`report` — запись и разбор профиля; `perf annotate` — по инструкциям; `perf script` — текстовый вывод для дальнейшей обработки.
- `perf trace` — лёгкая альтернатива `strace` на основе perf; удобна, когда `strace` слишком сильно замедляет.
- `-g` включает стеки вызовов; для символов ядра нужны отладочные пакеты (`linux-image-$(uname -r)-dbgsym`, `kernel-debuginfo`) и доступ к `/proc/kallsyms`. При `kptr_restrict=1` адреса ядра скрыты от непривилегированных пользователей.
- `perf_event_paranoid`: `2` ограничивает профилирование пользовательскими процессами, `3` запрещает непривилегированным большую часть счётчиков, `1` и ниже разрешают больше. Не снижай значение на проде без необходимости.
- `perf sched` и `perf lock` помогают при проблемах с планировщиком и блокировками; `perf probe` добавляет динамические точки.
- Если `perf` отсутствует, установи пакет `linux-tools-$(uname -r)` (Debian/Ubuntu), `perf` (RHEL/Fedora) или `linux-perf` (Arch).

## Шаг 4. bpftrace и bpftool

```sh
sudo bpftrace -l 'tracepoint:syscalls:*' | head
sudo bpftrace -l 'kprobe:vfs_*'
sudo bpftrace -e 'tracepoint:syscalls:sys_enter_open { printf("%s %s\n", comm, str(args.filename)); }'
sudo bpftrace -e 'tracepoint:raw_syscalls:sys_enter { @[comm] = count(); }'
sudo bpftrace -e 'tracepoint:syscalls:sys_exit_read { @[comm] = hist(args.ret); }'
sudo bpftrace -e 'tracepoint:block:block_rq_issue { printf("%d %s %d\n", pid, comm, args.bytes); }'
sudo bpftrace -e 'profile:hz:99 { @[kstack] = count(); }'
sudo bpftrace -e 'profile:hz:99 /pid == <PID>/ { @[ustack] = count(); }'
sudo bpftrace -p <PID> -e 'tracepoint:raw_syscalls:sys_enter { @[comm] = count(); }'
sudo bpftrace -c './prog' -e 'tracepoint:raw_syscalls:sys_enter { @[comm] = count(); }'
```

- `bpftrace -l` показывает доступные пробы (tracepoint, kprobe, uprobe, software, hardware, profile). `-p <PID>` ограничивает трассировку процессом, `-c '<команда>'` запускает команду и трассирует её.
- Программа состоит из проб и действий: `probe { action }`; фильтр задаётся `/условие/`. `@` — агрегаты (`count()`, `sum()`, `hist()`, `avg()`), `comm` — имя процесса, `pid`, `args` — аргументы пробы, `str()` — строка по указателю, `kstack`/`ustack` — стеки ядра и пользователя.
- В новых версиях `bpftrace` доступ к полям аргументов — через точку (`args.filename`), в старых — через стрелку (`args->filename`). Если синтаксис не принимается, проверь `bpftrace --version` и подбери форму.
- Для загрузки BPF-программ нужны root или набор capabilities (`CAP_BPF`, `CAP_PERFMON`, `CAP_SYS_ADMIN` — зависит от ядра). `kernel.unprivileged_bpf_disabled=1` запрещает загрузку непривилегированным пользователям.
- Готовые инструменты из `bcc`: `execsnoop`, `opensnoop`, `biolatency`, `biosnoop`, `tcpretrans`, `runqlat`, `cachestat`, `funccount`. Список: `ls /usr/share/bcc/tools`.

`bpftool` — низкоуровневый доступ к BPF-объектам:

```sh
bpftool prog list
bpftool prog show id <ID>
bpftool prog dump xlated id <ID>
bpftool map list
bpftool link list
bpftool cgroup tree
bpftool feature probe
bpftool btf dump file /sys/kernel/btf/vmlinux format c | head
```

`bpftool` полезен, чтобы понять, какие программы уже загружены (в том числе чужими агентами), какие карты и связи существуют, и какие возможности поддерживает ядро. Подробности и актуальные примеры — в [документации bpftrace](https://bpftrace.org/) и [bpftool](https://github.com/libbpf/bpftool).

## Шаг 5. ftrace и trace-cmd

```sh
ls /sys/kernel/tracing/
ls /sys/kernel/debug/tracing/
sudo mount -t tracefs nodev /sys/kernel/tracing
cat /sys/kernel/tracing/available_tracers
cat /sys/kernel/tracing/current_tracer
```

Ручная работа через tracefs:

```sh
cd /sys/kernel/tracing
echo 0 | sudo tee tracing_on
echo function_graph | sudo tee current_tracer
echo vfs_read | sudo tee set_ftrace_filter
echo 1 | sudo tee tracing_on
sudo cat trace_pipe
echo 0 | sudo tee tracing_on
echo nop | sudo tee current_tracer
```

- Трассировщики: `function` (вызовы функций, один уровень, быстрый), `function_graph` (с длительностью, медленнее), `nop` (выключить), `irqsoff`, `preemptirqsoff`, `sched_switch`, `wakeup`, `hwlat`.
- `set_ftrace_filter` ограничивает набор функций — обязательно задавай фильтр, иначе объём трассы огромен. `set_ftrace_notrace` исключает функции.
- `trace_pipe` читается потоково, `trace` — буфер целиком. `tracing_on` включает и выключает запись, `buffer_size_kb` задаёт размер буфера на CPU, `events/` включает отдельные события (`events/syscalls/sys_enter_openat/enable`).
- `tracefs` обычно смонтирован в `/sys/kernel/tracing`; на старых системах — `/sys/kernel/debug/tracing`. Монтирование требует root.
- После отладки верни `current_tracer=nop` и очисти буфер (`echo > trace`), чтобы не оставлять нагрузку.

`trace-cmd` — обёртка над ftrace:

```sh
sudo trace-cmd record -p function -l vfs_read
sudo trace-cmd record -p function_graph -l do_sys_open -- sleep 5
sudo trace-cmd report
sudo trace-cmd list -f | grep -i tcp
sudo trace-cmd reset
```

- `-p` — трассировщик, `-l` — функция, `-g` — граф вызовов только для указанной функции, `report` — разбор файла `trace.dat`.
- На рабочих системах ограничивай запись несколькими секундами и фильтром по функциям.

## Шаг 6. dmesg и журнал ядра

```sh
dmesg -T
dmesg -T -w
dmesg -T | tail -100
dmesg -l err,crit,alert,emerg
dmesg --level=err,warn
dmesg -H
dmesg -x
journalctl -k
journalctl -k -b
journalctl -k -b -p err
journalctl -k --since "10 min ago"
```

- `dmesg -T` показывает человеческое время (с поправкой на часовой пояс и сон), `-w` — следить за новыми сообщениями, `-l`/`--level` — фильтр по уровню, `-x` — расшифровка уровней и флагов, `-H` — интерактивный вывод.
- `dmesg -c` очищает кольцевой буфер; не используй его на рабочей машине, пока не сохранил вывод — сообщения будут потеряны.
- `journalctl -k` читает тот же журнал ядра через `journald`, с точными метками времени и возможностью фильтровать по загрузке (`-b`). После `suspend`/смены времени `dmesg -T` может показывать неверное время — сверяй с `journalctl -k -o short-precise`.
- `kernel.dmesg_restrict=1` закрывает `dmesg` для непривилегированных пользователей; для чтения нужен root.
- Размер буфера задаётся параметром ядра `log_buf_len=` и `dmesg --buffer-size`.

## Шаг 7. Сеть: ss, tcpdump, dropwatch, sysdig

```sh
ss -tulpn
ss -tulpn -4
ss -tulpn -6
ss -s
ss -tnp state established
ss -tnp state time-wait | wc -l
ss -i
ss -lntp '( sport = :443 )'
ss -m
tcpdump -nn -i any port 443 -c 20
tcpdump -i any -nn -s0 -w /tmp/capture.pcap
tcpdump -nn -i eth0 'tcp[tcpflags] & (tcp-syn|tcp-fin) != 0'
tcpdump -r /tmp/capture.pcap -nn
sudo dropwatch -l kas
nstat -az
sysdig -c topprocs_cpu
sysdig "proc.name=nginx and fd.type=file"
```

- `ss -tulpn` — слушающие TCP и UDP сокеты с процессами; `-s` — сводка; `-i` — параметры TCP (rtt, cwnd, ретрансмиты); `-m` — память сокетов. `ss -K` принудительно закрывает соединение — применяй осторожно.
- `tcpdump` требует `CAP_NET_RAW`/`CAP_NET_ADMIN`; на продакшене ограничивай фильтром, числом пакетов (`-c`) и длительностью, а полный дамп пиши в файл с ограничением размера.
- `dropwatch -l kas` показывает ядро, отбрасывающее пакеты (нужна символика ядра). `nstat -az` и `nstat -az | grep -iE 'drop|error'` дают счётчики отбрасываний и ошибок из `/proc/net/netstat` и `/proc/net/snmp`.
- `sysdig` — трассировка системных вызовов и событий с фильтрами и готовыми chisels; требует загрузки модуля/драйвера, в контейнерах ограничен. `csysdig` — текстовый интерфейс.
- Сетевые проверки, DNS, фаервол и TLS подробнее — в [общем руководстве koda-devops](../../koda-devops/references/common.md).

## Шаг 8. pidstat, lsof, iotop

```sh
pidstat 1
pidstat -u -p <PID> 1
pidstat -r -p <PID> 1
pidstat -d 1
pidstat -w 1
pidstat -t 1
pidstat -G <name> 1
lsof -p <PID>
lsof -nP -i :8080
lsof +D /var/log
lsof +L1
lsof | grep deleted
iotop -oPa
fuser -v /path/to/file
```

- `pidstat -u` — CPU по процессам, `-r` — память, `-d` — ввод-вывод, `-w` — переключения контекста (полезно при высокой нагрузке от системных вызовов), `-t` — потоки, `-G` — по имени.
- `lsof -p <PID>` — открытые файлы и сокеты процесса; `-i :порт` — кто держит порт; `+D` обходит дерево каталога (медленно); `+L1` и `grep deleted` находят удалённые, но открытые файлы, которые занимают место на диске.
- `iotop -oPa` показывает только активные процессы с накопленными суммами; работает при включённом `CONFIG_TASK_IO_ACCOUNTING`.

## Шаг 9. Анализ загрузки CPU

```sh
uptime
nproc
top -b -n1 | head -20
top -H -p <PID>
ps -eo pid,ppid,stat,%cpu,%mem,etime,cmd --sort=-%cpu | head -20
ps -eLo pid,tid,psr,pcpu,stat,comm --sort=-pcpu | head -20
mpstat -P ALL 1
cat /proc/loadavg
cat /proc/stat | head
cat /proc/pressure/cpu
cat /proc/softirqs
cat /proc/interrupts | head
```

- Сравни load average с числом CPU (`nproc`). Load average включает задачи в D-state, поэтому высокая нагрузка при низкой загрузке CPU означает ожидание ввода-вывода, а не нехватку процессора.
- В `top` смотри `us` (пользователь), `sy` (ядро), `wa` (ожидание ввода-вывода), `hi`/`si` (аппаратные и программные прерывания), `st` (украденное гипервизором). Высокий `sy` при низком `us` — повод проверить системные вызовы (`strace -c`, `pidstat -w`, `perf top`).
- Высокий `si` и загрузка `ksoftirqd` указывают на сеть или диски; `hi` — на драйверы и оборудование.
- Один поток, загруженный на 100%, при простое остальных ядер: ищи через `top -H` и `ps -eLo`; проверь `psr` (на каком ядре выполняется поток).
- `st` больше нескольких процентов на виртуальной машине — проблема гипервизора или шумных соседей, а не гостевой системы.

## Шаг 10. Анализ загрузки диска

```sh
iostat -xz 1
iotop -oPa
pidstat -d 1
lsblk -o NAME,ROTA,SCHED,SIZE,MOUNTPOINTS
cat /sys/block/<dev>/queue/scheduler
cat /proc/diskstats
cat /proc/pressure/io
dmesg -T | grep -iE 'I/O error|ata[0-9]|nvme|timeout|resetting'
```

- `%util` около 100, растущие `await` и `aqu-sz` — признак насыщения устройства. Высокий `await` при низком `%util` бывает на сетевых и виртуализированных дисках из-за задержек бэкенда.
- `pidstat -d 1` показывает, какой процесс создаёт нагрузку; `iotop -oPa` — суммарно по процессам.
- Планировщик ввода-вывода смотри в `/sys/block/<dev>/queue/scheduler`: `none` (для NVMe), `mq-deadline` (универсальный), `bfq` (для медленных дисков и интерактивных задач). Смена планировщика — через `udev`-правило или `echo` в файл; для постоянной настройки используй `/etc/udev/rules.d/`.
- `dmesg` с ошибками `I/O error`, `ata`/`nvme` и `resetting` — повод проверить SMART и кабели (см. [диагностика](diagnostics.md)).
- Для нагрузочного теста используй `fio` на отдельном файле/устройстве, а не на рабочей ФС; тест создаёт значительную нагрузку.

## Проверка результата

- Трассировка ограничена по времени и объёму, после неё отключены трассировщики (`echo nop > current_tracer`, `trace-cmd reset`), удалены временные дампы с данными.
- `dmesg -T` и `journalctl -k -b -p err` не содержат новых ошибок, появившихся после изменения.
- Вывод инструментов сохранён в отчёт вместе с командами и временем запуска.
- В отчёте отделяй измеренное от предположений и укажи, какие проверки не удалось выполнить (нет прав, нет пакетов, нет доступа к машине).
