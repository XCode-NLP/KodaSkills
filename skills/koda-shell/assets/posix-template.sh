#!/bin/sh
# Шаблон переносимого сценария POSIX sh.
# Замени описание, параметры и логику на свои.

set -eu

prog=${0##*/}

usage() {
    printf 'Usage: %s [-n] [--] file ...\n' "$prog"
}

log() {
    printf '%s: %s\n' "$prog" "$*" >&2
}

die() {
    printf '%s: error: %s\n' "$prog" "$*" >&2
    exit 1
}

dry_run=0
while getopts ':nh' opt; do
    case $opt in
        n) dry_run=1 ;;
        h) usage; exit 0 ;;
        :) log "option -$OPTARG requires an argument"; usage >&2; exit 2 ;;
        \?) log "unknown option -$OPTARG"; usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))

if [ "$#" -eq 0 ]; then
    usage >&2
    exit 2
fi

tmpdir=
cleanup() {
    status=$?
    if [ -n "${tmpdir:-}" ] && [ -d "$tmpdir" ]; then
        rm -rf -- "$tmpdir"
    fi
    exit "$status"
}

trap cleanup 0
trap 'exit 130' INT
trap 'exit 143' TERM

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/${prog}.XXXXXX") || die "cannot create temporary directory"

for arg in "$@"; do
    case $arg in
        -) die "reading standard input is not implemented in the template" ;;
        *) [ -f "$arg" ] || die "not a regular file: $arg" ;;
    esac
    if [ "$dry_run" -eq 1 ]; then
        log "would process: $arg"
    else
        log "processing: $arg"
    fi
done
