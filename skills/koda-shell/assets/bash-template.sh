#!/usr/bin/env bash
# Шаблон строгого сценария Bash.
# Проверь bash --version: ассоциативные массивы и mapfile требуют Bash 4+.

set -Eeuo pipefail

prog=${0##*/}

usage() {
    printf 'Usage: %s [-n] [-o FILE] [--] file ...\n' "$prog"
}

log() {
    printf '%s: %s\n' "$prog" "$*" >&2
}

die() {
    printf '%s: error: %s\n' "$prog" "$*" >&2
    exit 1
}

on_err() {
    printf '%s: error at line %s: %s (status %s)\n' \
        "$prog" "$LINENO" "$BASH_COMMAND" "$?" >&2
}

cleanup() {
    status=$?
    if [[ -n ${tmpdir:-} && -d $tmpdir ]]; then
        rm -rf -- "$tmpdir"
    fi
    exit "$status"
}

trap on_err ERR
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

dry_run=0
out_file=
while getopts ':no:h' opt; do
    case $opt in
        n) dry_run=1 ;;
        o) out_file=$OPTARG ;;
        h) usage; exit 0 ;;
        :) printf '%s: option -%s requires an argument\n' "$prog" "$OPTARG" >&2; usage >&2; exit 2 ;;
        \?) printf '%s: unknown option -%s\n' "$prog" "$OPTARG" >&2; usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))

if [[ $# -eq 0 ]]; then
    usage >&2
    exit 2
fi

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/${prog}.XXXXXX") || die "cannot create temporary directory"

files=()
for arg in "$@"; do
    if [[ $arg == - ]]; then
        log "reading standard input is not implemented in the template"
        continue
    fi
    [[ -f $arg ]] || die "not a regular file: $arg"
    files+=("$arg")
done

if (( ${#files[@]} == 0 )); then
    die "no input files"
fi

mapfile -t sorted < <(printf '%s\n' "${files[@]}" | LC_ALL=C sort)

for file in "${sorted[@]}"; do
    if (( dry_run )); then
        log "would process: $file"
    else
        log "processing: $file"
    fi
done

if [[ -n $out_file ]]; then
    printf '%s\n' "${sorted[@]}" > "$out_file"
fi
