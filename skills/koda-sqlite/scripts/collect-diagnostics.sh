#!/usr/bin/env bash
# Собирает базовые сведения о базе SQLite для разбора проблемы.
# Скрипт выполняет только читающие запросы и открывает базу в режиме -readonly.
# Перед передачей результатов удали персональные данные, токены и секреты.

set -euo pipefail

usage() {
    cat <<'EOF'
Использование:
  collect-diagnostics.sh DB [--output-dir DIR] [--check] [--integrity]

Параметры:
  DB                 Путь к файлу базы SQLite
  --output-dir DIR   Каталог для результатов (по умолчанию создаётся новый)
  --check            Выполнить PRAGMA quick_check и PRAGMA foreign_key_check
  --integrity        Выполнить PRAGMA integrity_check (может быть долго)
  -h, --help         Показать эту справку

Переменные окружения:
  SQLITE3_BIN        Путь к клиенту sqlite3 (по умолчанию: sqlite3)

Перед передачей результатов удали пароли, персональные данные и секреты.
EOF
}

SQLITE3_BIN="${SQLITE3_BIN:-sqlite3}"
DB_PATH=""
OUTPUT_DIR=""
RUN_QUICK_CHECK=0
RUN_INTEGRITY_CHECK=0

while [ $# -gt 0 ]; do
    case "$1" in
        --output-dir)
            if [ $# -lt 2 ]; then
                echo "Не указан каталог для результатов" >&2
                exit 2
            fi
            OUTPUT_DIR="$2"
            shift 2
            ;;
        --check)
            RUN_QUICK_CHECK=1
            shift
            ;;
        --integrity)
            RUN_INTEGRITY_CHECK=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Неизвестный параметр: $1" >&2
            usage >&2
            exit 2
            ;;
        *)
            if [ -n "$DB_PATH" ]; then
                echo "Можно указать только один файл базы" >&2
                exit 2
            fi
            DB_PATH="$1"
            shift
            ;;
    esac
done

if [ -z "$DB_PATH" ]; then
    echo "Не указан файл базы" >&2
    usage >&2
    exit 2
fi

if [ ! -r "$DB_PATH" ]; then
    echo "Файл базы не читается: $DB_PATH" >&2
    exit 1
fi

if ! command -v "$SQLITE3_BIN" >/dev/null 2>&1; then
    echo "Клиент $SQLITE3_BIN не найден. Укажи SQLITE3_BIN или установи sqlite3." >&2
    exit 1
fi

if [ -z "$OUTPUT_DIR" ]; then
    OUTPUT_DIR="sqlite-diagnostics-$(date -u +%Y%m%dT%H%M%SZ)"
fi
mkdir -p "$OUTPUT_DIR"

SQLITE_ARGS=(-readonly -batch -noinit -header -list -cmd ".timeout 2000")

run_sql() {
    local name="$1"
    local sql="$2"
    local file="$OUTPUT_DIR/$name.txt"
    {
        echo "# Запрос: $sql"
        echo "# Время (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        "$SQLITE3_BIN" "${SQLITE_ARGS[@]}" "$DB_PATH" "$sql" 2>&1 || echo "# Ошибка выполнения запроса"
    } > "$file"
    echo "Записано: $file"
}

{
    echo "Собранные сведения могут содержать имена таблиц, схему и параметры базы."
    echo "Перед передачей удали персональные данные, токены, секреты и пути, раскрывающие инфраструктуру."
} > "$OUTPUT_DIR/README.txt"

{
    echo "# Время (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "# Файл базы: $DB_PATH"
    echo "# ОС: $(uname -a)"
    echo "# Версия sqlite3: $("$SQLITE3_BIN" --version 2>&1 || true)"
    echo
    echo "# Файлы базы:"
    ls -l "$DB_PATH" "$DB_PATH-wal" "$DB_PATH-shm" "$DB_PATH-journal" 2>&1 || true
    echo
    echo "# Каталог базы:"
    ls -ld "$(dirname "$DB_PATH")" 2>&1 || true
    echo
    echo "# Свободное место:"
    df -h "$(dirname "$DB_PATH")" 2>&1 || true
} > "$OUTPUT_DIR/environment.txt"
echo "Записано: $OUTPUT_DIR/environment.txt"

run_sql "version" "SELECT sqlite_version() AS sqlite_version, sqlite_source_id() AS sqlite_source_id;"
run_sql "compile_options" "PRAGMA compile_options;"
run_sql "database_list" "PRAGMA database_list;"

SETTINGS_FILE="$OUTPUT_DIR/settings.txt"
{
    echo "# Время (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo
    for pragma in journal_mode foreign_keys busy_timeout synchronous cache_size mmap_size temp_store page_size page_count freelist_count auto_vacuum user_version application_id encoding locking_mode wal_autocheckpoint journal_size_limit trusted_schema query_only max_page_count cell_size_check; do
        echo "## $pragma"
        "$SQLITE3_BIN" "${SQLITE_ARGS[@]}" "$DB_PATH" "PRAGMA $pragma;" 2>&1 || echo "# Ошибка выполнения запроса"
        echo
    done
} > "$SETTINGS_FILE"
echo "Записано: $SETTINGS_FILE"

run_sql "schema" "SELECT type, name, tbl_name, sql
FROM sqlite_master
WHERE sql IS NOT NULL
ORDER BY type, name;"

run_sql "table_list" "SELECT schema, name, type, ncol, wr, strict
FROM pragma_table_list
WHERE schema = 'main'
ORDER BY type, name;"

run_sql "indexes" "SELECT m.name AS table_name, il.name AS index_name, il.\"unique\" AS is_unique, il.origin, il.partial
FROM sqlite_master AS m
JOIN pragma_index_list(m.name) AS il
WHERE m.type = 'table'
ORDER BY m.name, il.name;"

run_sql "table_sizes" "SELECT name, SUM(pgsize) AS bytes
FROM dbstat
GROUP BY name
ORDER BY bytes DESC;"

if [ "$RUN_QUICK_CHECK" -eq 1 ]; then
    run_sql "quick_check" "PRAGMA quick_check;"
fi

if [ "$RUN_INTEGRITY_CHECK" -eq 1 ]; then
    run_sql "integrity_check" "PRAGMA integrity_check;"
fi

if [ "$RUN_QUICK_CHECK" -eq 1 ] || [ "$RUN_INTEGRITY_CHECK" -eq 1 ]; then
    run_sql "foreign_key_check" "SELECT COUNT(*) AS violations FROM pragma_foreign_key_check;
SELECT * FROM pragma_foreign_key_check LIMIT 200;"
fi
