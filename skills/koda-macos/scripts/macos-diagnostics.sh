#!/usr/bin/env bash
# Сбор базовой информации о macOS. Сценарий только читает состояние,
# не изменяет систему и не запускает команды с sudo.

set -Eeuo pipefail

section() {
    printf '\n== %s ==\n' "$1"
}

show() {
    printf '\n$ %s\n' "$*"
    if ! "$@" 2>&1; then
        printf '(команда завершилась с ошибкой)\n'
    fi
}

section "Версия и архитектура"
show sw_vers
show uname -m
show sysctl -n hw.optional.arm64
show sysctl -n sysctl.proc_translated
show arch
show xcode-select -p
if command -v brew >/dev/null 2>&1; then
    show brew --version
    show brew --prefix
else
    printf '\nHomebrew не найден в PATH\n'
fi
show launchctl version

section "Защита системы"
show csrutil status
show spctl --status
show fdesetup status
if [[ -x /usr/libexec/ApplicationFirewall/socketfilterfw ]]; then
    show /usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate
    show /usr/libexec/ApplicationFirewall/socketfilterfw --getstealthmode
fi

section "Диски, снимки и память"
show df -h
show diskutil list
printf '\n$ tmutil listlocalsnapshots /\n'
tmutil listlocalsnapshots / 2>&1 | head -20 || true
show vm_stat
show sysctl vm.swapusage

section "Службы и процессы"
printf '\n$ launchctl list | head -20\n'
launchctl list 2>&1 | head -20 || true
printf '\n$ ps -axo pid,ppid,%%cpu,%%mem,etime,command | sort -k3 -nr | head -15\n'
ps -axo pid,ppid,%cpu,%mem,etime,command 2>&1 | sort -k3 -nr | head -15 || true
