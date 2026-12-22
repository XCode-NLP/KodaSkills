# Пространства имён, capabilities и контейнеры

Руководство по пространствам имён Linux, утилитам `unshare`, `nsenter` и `lsns`, capabilities, seccomp, overlayfs, отличию `chroot` от контейнера и системному взгляду на Docker и Podman. Смежные материалы: [ресурсы и cgroups](processes-memory-cgroups.md), [безопасность](security.md), [трассировка](tracing-observability.md).

## Шаг 1. Пространства имён

| Пространство имён | Что изолирует | Флаг `unshare` |
|---|---|---|
| `mnt` | Точки монтирования | `--mount` |
| `pid` | Номера процессов (PID 1 в новом пространстве) | `--pid` |
| `net` | Сетевые интерфейсы, порты, таблицы маршрутизации и правила | `--net` |
| `uts` | Имя хоста и доменное имя | `--uts` |
| `ipc` | System V IPC, очереди сообщений POSIX | `--ipc` |
| `user` | UID/GID и capabilities внутри пространства | `--user` |
| `cgroup` | Видимость иерархии cgroups | `--cgroup` |
| `time` | Монотонные и загрузочные часы (с ядра 5.6) | `--time` |

```sh
lsns
lsns -t net
lsns -p <PID>
ls -l /proc/<PID>/ns/
readlink /proc/<PID>/ns/net
```

- `lsns` перечисляет пространства имён и процессы в них; `-t net` фильтрует по типу, `-p <PID>` — пространства конкретного процесса.
- Ссылки в `/proc/<PID>/ns/` показывают, какие пространства у процесса и общие ли они с другими (совпадающий `readlink` — общее пространство).
- Новое пространство имён создаётся системным вызовом `clone`/`unshare`. Для сети его создают `ip netns add` и сетевые стек-утилиты, для контейнеров — движок контейнеров.

## Шаг 2. unshare

```sh
unshare --pid --fork --mount-proc bash
unshare --net --fork --mount-proc bash
unshare --user --map-root-user bash
unshare --mount --uts --ipc --fork bash
unshare --uts --fork hostname isolated-host
```

- `unshare --pid --fork --mount-proc bash` — новое PID-пространство; `--fork` обязателен, иначе `bash` окажется в родительском пространстве, а `--mount-proc` смонтирует `/proc` для нового PID-пространства.
- `unshare --net` создаёт пустое сетевое пространство: в нём только `lo`, интерфейсы нужно поднимать вручную.
- `unshare --user --map-root-user` запускает процесс с UID 0 внутри нового пользовательского пространства и без реальных привилегий на хосте. Это основа rootless-контейнеров; доступность зависит от ограничений дистрибутива (`kernel.unprivileged_userns_clone`, AppArmor).
- `unshare --mount` требует предварительно сделать монтирования приватными, иначе изменения видны в родительском пространстве: `mount --make-rprivate /`.
- Без `sudo` можно создавать только пользовательские пространства имён, если это разрешено; создание `mnt`, `pid`, `net`, `uts` от обычного пользователя без пользовательского пространства требует `CAP_SYS_ADMIN`.

## Шаг 3. nsenter и ip netns

```sh
nsenter -t <PID> -n ip addr
nsenter -t <PID> -m -u -i -n -p --root
nsenter -t <PID> -a
nsenter --net=/var/run/netns/<name> ip addr
ip netns list
ip netns add lab
ip netns exec lab ip addr
ip netns pids lab
ip link set veth1 netns lab
```

- `nsenter -t <PID> -n` входит в сетевое пространство процесса — удобно, чтобы увидеть его интерфейсы и сокеты без входа в контейнер.
- `nsenter -t <PID> -a` входит во все пространства; `--root` и `-w` (рабочий каталог) помогают получить полноценную среду процесса.
- `ip netns add` создаёт пространство имён и монтирует его в `/var/run/netns/<name>`; `ip netns exec` выполняет команду внутри. `ip netns pids` показывает процессы в пространстве.
- Сетевое пространство можно удалить, только когда в нём нет процессов: `ip netns delete <name>`. Процессы из него не исчезнут сами — найди их через `ip netns pids`.
- Для подключения интерфейса в пространство нужна пара veth: `ip link add veth0 type veth peer name veth1`, `ip link set veth1 netns lab`, затем настройка адресов и маршрутов в обоих концах.

## Шаг 4. Capabilities

```sh
capsh --print
getpcaps <PID>
grep -E '^Cap' /proc/<PID>/status
capsh --decode=0000000000000000
getcap -r / 2>/dev/null
getcap /usr/bin/ping
setcap cap_net_bind_service=+ep /usr/local/bin/myserver
setcap -r /usr/local/bin/myserver
```

- `capsh --print` показывает текущие capabilities, bounding set и пояснения; `getpcaps <PID>` — capabilities процесса.
- Поля в `/proc/<PID>/status`: `CapInh` (наследуемые), `CapPrm` (разрешённые), `CapEff` (действующие), `CapBnd` (bounding set), `CapAmb` (ambient). `CapEff` — то, что процесс реально может сейчас.
- Файловые capabilities задаются на бинарник: `+ep` (effective и permitted), `+p` (permitted), `+i` (inheritable). После `setcap` бинарник не должен находиться на ФС с `nosuid`.
- Минимальные наборы: привязка к порту < 1024 — `cap_net_bind_service`; `ping` — `cap_net_raw`; `tcpdump` — `cap_net_raw,cap_net_admin`; изменение времени — `cap_sys_time`; трассировка чужих процессов — `cap_sys_ptrace`. `cap_sys_admin` почти равен root: давать его службе опасно.
- В systemd используй `CapabilityBoundingSet=` и `AmbientCapabilities=`, а не `setcap`, если служба запускается юнитом.
- Проверяй setuid-бинарники: `find / -xdev -perm -4000 -type f -ls`. Лишние setuid-программы — риск; но не снимай бит вслепую, сначала проверь, кто им пользуется.
- В контейнерах Docker по умолчанию набор capabilities шире, чем нужно. Отбрасывай лишнее: `--cap-drop=ALL --cap-add=NET_BIND_SERVICE`.

## Шаг 5. seccomp

```sh
grep Seccomp /proc/<PID>/status
systemctl show <unit> -p SystemCallFilter
```

- Поле `Seccomp` в `/proc/<PID>/status`: `0` — фильтр отключён, `2` — включён фильтр (режим `SECCOMP_MODE_FILTER`). Значение `1` — строгий режим, встречается редко.
- В systemd фильтр задаётся `SystemCallFilter=` (белый или чёрный список групп), `SystemCallArchitectures=native`, `RestrictAddressFamilies=`.
- В Docker: `--security-opt seccomp=default` (профиль по умолчанию), `--security-opt seccomp=/path/profile.json`, `seccomp=unconfined` — отключает фильтр и ослабляет защиту.
- seccomp не заменяет capabilities и AppArmor/SELinux: это дополнительный слой, ограничивающий системные вызовы. Не отключай его для обхода ошибки без понимания, какой вызов нужен приложению.
- Диагностика: `strace` показывает, на каком вызове приложение получает `EPERM`/`SIGSYS`; `journalctl -k` и `ausearch` — записи о срабатывании.

## Шаг 6. overlayfs

```sh
sudo mkdir -p /overlay/lower /overlay/upper /overlay/work /overlay/merged
sudo mount -t overlay overlay \
    -o lowerdir=/overlay/lower,upperdir=/overlay/upper,workdir=/overlay/work \
    /overlay/merged
findmnt -T /overlay/merged
mount | grep overlay
stat -f -c %T /overlay/merged
```

- `lowerdir` — базовые слои только для чтения (можно перечислить несколько через `:`), `upperdir` — слой изменений, `workdir` — рабочий каталог ядра, должен быть на той же ФС, что `upperdir`, и пустым на момент монтирования.
- При записи в файл из нижнего слоя ядро копирует его в `upperdir` (copy-up). Удаление файла создаёт в верхнем слое whiteout-маркер, скрывающий нижний файл.
- Изменения в `lowerdir` напрямую не видны в смонтированном overlay; изменения в `upperdir` можно потерять, если смонтировать overlay заново без него.
- В контейнерах overlayfs — обычный способ собрать rootfs: у Docker это `/var/lib/docker/overlay2/`, у Podman — `~/.local/share/containers/storage/overlay/`. `df -h` для overlay показывает размер ФС, а не реальное место, занятое слоями; смотри `docker system df` или `podman system df`.
- Проверка: `findmnt -T <путь>` и `cat /proc/self/mountinfo | grep overlay`. `mount` с `-t overlay` требует `CAP_SYS_ADMIN`.

## Шаг 7. chroot против контейнера

```sh
sudo mount --bind /dev /mnt/dev
sudo mount --bind /proc /mnt/proc
sudo mount --bind /sys /mnt/sys
sudo chroot /mnt /bin/bash
```

- `chroot` меняет корневой каталог процесса, но не изолирует PID, сеть, IPC, UTS и capabilities. Процесс сохраняет права root хоста, видит процессы хоста (через смонтированный `/proc`), разделяет сеть и может выйти из корня при наличии `CAP_SYS_CHROOT` и открытого дескриптора каталога.
- `chroot` — инструмент восстановления и сборки, а не изоляции: он уместен для chroot в live-среде (переустановка загрузчика, сброс пароля, пересборка initramfs) и для сборки пакетов.
- Контейнер = пространства имён + cgroups + capabilities/seccomp + rootfs (обычно overlayfs) + образ и метаданные. Изоляцию обеспечивает именно комбинация механизмов, а не `chroot`.
- Восстановление загрузчика из live-среды: смонтировать корень в `/mnt`, примонтировать `/dev`, `/proc`, `/sys` (и `/sys/firmware/efi` для UEFI), `chroot /mnt`, затем `grub-install`, `update-grub`, `update-initramfs -u`. После выхода размонтировать в обратном порядке.

## Шаг 8. Docker и Podman со стороны ядра

```sh
docker info 2>/dev/null | grep -iE 'cgroup|storage|runtime'
docker inspect <container> | grep -iE 'cgroup|cap|seccomp|namespace'
podman info 2>/dev/null
systemd-cgls /system.slice/docker-<id>.scope
systemd-cgtop
cat /sys/fs/cgroup/system.slice/docker-<id>.scope/memory.max
```

- `docker info` показывает драйвер cgroups (`systemd` или `cgroupfs`), версию cgroups (`2`) и драйвер хранилища (`overlay2`). Драйвер cgroups `systemd` предпочтителен: лимиты контейнеров видны как обычные cgroup-службы и работают с `systemctl`.
- Контейнер — это scope-юнит (Docker) или cgroup-группа (Podman) с namespaces. Потребление видно через `systemd-cgtop` и файлы cgroup, а не только через `docker stats`.
- Полезные ограничения при запуске:

```sh
docker run --rm \
    --cpus 1.5 --memory 512m --memory-swap 512m --pids-limit 100 \
    --read-only --tmpfs /tmp \
    --cap-drop=ALL --cap-add=NET_BIND_SERVICE \
    --security-opt no-new-privileges:true \
    --security-opt seccomp=default \
    image:tag
```

- `--pid=host`, `--network=host`, `--uts=host`, `--privileged`, `--cgroupns=host` ослабляют изоляцию. Применяй только с обоснованием; `--privileged` фактически даёт root на хосте.
- Не монтируй `/var/run/docker.sock` в контейнер без крайней необходимости: доступ к сокету равен root на хосте.
- Podman работает без демона и по умолчанию в rootless-режиме (пользовательское пространство имён); это меняет доступные capabilities и монтирования. `podman inspect` показывает те же поля namespaces/capabilities.
- Docker Compose, Kubernetes, Nginx и общие сетевые проверки — в навыке `koda-devops`; виртуальные машины и гипервизоры — в `virtualization`.

## Проверка результата

- `lsns`, `ls -l /proc/<PID>/ns/` и `nsenter -t <PID> -n ip addr` показывают ожидаемую изоляцию.
- `grep -E '^Cap|^Seccomp' /proc/<PID>/status` и `getpcaps <PID>` подтверждают минимальный набор capabilities и включённый seccomp.
- `findmnt -T <путь>` показывает overlayfs с нужными `lowerdir`, `upperdir` и `workdir`.
- `docker inspect`/`podman inspect` и `systemd-cgtop` подтверждают лимиты и cgroup-группу контейнера.
- После выхода из `chroot` проверь, что все bind-монтирования размонтированы (`findmnt`), а данные на хосте не изменены неожиданно.
