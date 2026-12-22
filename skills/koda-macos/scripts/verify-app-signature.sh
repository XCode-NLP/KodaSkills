#!/usr/bin/env bash
# Проверка подписи, оценки Gatekeeper и билета нотаризации для .app, .pkg или .dmg.
# Сценарий только читает состояние и не изменяет файлы.

set -Eeuo pipefail

prog=${0##*/}
status=0

usage() {
    printf 'Использование: %s <путь к .app, .pkg или .dmg>\n' "$prog"
}

check() {
    local label=$1
    shift
    printf '\n== %s ==\n' "$label"
    if "$@" 2>&1; then
        printf 'OK\n'
    else
        printf 'ОШИБКА\n'
        status=1
    fi
}

if [[ $# -ne 1 ]]; then
    usage >&2
    exit 2
fi

target=$1
if [[ ! -e $target ]]; then
    printf '%s: путь не существует: %s\n' "$prog" "$target" >&2
    exit 2
fi

case $target in
    *.app)
        check "Проверка подписи приложения" \
            codesign --verify --deep --strict --verbose=2 "$target"
        check "Сведения о подписи" \
            codesign -dv --verbose=4 "$target"
        check "Entitlements" \
            codesign -d --entitlements - "$target"
        check "Оценка Gatekeeper" \
            spctl --assess --type execute --verbose=4 "$target"
        ;;
    *.pkg)
        check "Проверка подписи установщика" \
            pkgutil --check-signature "$target"
        check "Оценка Gatekeeper" \
            spctl --assess --type install --verbose=4 "$target"
        ;;
    *.dmg)
        check "Оценка Gatekeeper для образа" \
            spctl --assess --type open --verbose=4 "$target"
        ;;
    *)
        check "Проверка подписи" \
            codesign --verify --strict --verbose=2 "$target"
        check "Оценка Gatekeeper" \
            spctl --assess --type execute --verbose=4 "$target"
        ;;
esac

if command -v xcrun >/dev/null 2>&1; then
    check "Билет нотаризации" \
        xcrun stapler validate "$target"
else
    printf '\nxcrun не найден: проверка билета нотаризации пропущена\n'
fi

exit "$status"
