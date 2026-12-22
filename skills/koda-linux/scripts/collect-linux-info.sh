#!/usr/bin/env bash
# Сбор базовой информации о системе Linux (только чтение).
# Использование: ./collect-linux-info.sh [файл-отчёта]
# Отчёт может содержать сведения о системе и её конфигурации:
# перед отправкой просмотрите его и удалите секреты.

set -u
set -o pipefail
umask 077

out="${1:-linux-info-$(hostname -s 2>/dev/null || echo host)-$(date +%Y%m%d-%H%M%S).txt}"

section() {
    printf '\n===== %s =====\n' "$1"
}

run() {
    printf '\n$ %s\n' "$*"
    if ! command -v "$1" >/dev/null 2>&1; then
        printf '(команда %s не найдена)\n' "$1"
        return 0
    fi
    "$@" 2>&1 || true
}

{
    section "Окружение"
    run uname -a
    run cat /etc/os-release
    run id
    run uptime
    run hostnamectl

    section "Загрузка и ядро"
    run cat /proc/cmdline
    run ls -1 /boot
    run systemd-analyze time
    run systemd-analyze blame

    section "Ресурсы"
    run free -h
    run nproc
    run lscpu
    run cat /proc/loadavg
    run cat /proc/pressure/cpu
    run cat /proc/pressure/memory
    run cat /proc/pressure/io

    section "Диски и файловые системы"
    run df -hT
    run df -i
    run lsblk
    run findmnt

    section "Cgroups"
    run stat -fc %T /sys/fs/cgroup
    run systemd-cgtop --batch --iterations=1 --delay=1

    section "Модули"
    run lsmod

    section "systemd"
    run systemctl --version
    run systemctl list-units --failed --no-pager
    run systemctl list-timers --all --no-pager

    section "Сеть"
    run ip -br addr
    run ip route
    run ss -s
    run ss -tulpn

    section "Журналы и ошибки"
    run dmesg -T
    run journalctl -k -b -p err --no-pager
    run journalctl -b -p err --no-pager -n 200

    section "Безопасность"
    run getenforce
    run aa-status
    run mokutil --sb-state
    run sysctl kernel.kptr_restrict kernel.dmesg_restrict kernel.yama.ptrace_scope
    run sysctl kernel.unprivileged_bpf_disabled kernel.perf_event_paranoid
} > "$out"

printf 'Отчёт записан: %s\n' "$out"
