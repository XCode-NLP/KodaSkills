#!/usr/bin/env bash
# Собирает базовые сведения о MySQL/MariaDB для разбора инцидента.
# Скрипт выполняет только читающие команды и не принимает пароль аргументом.
# Используй файл с правами 600 через --defaults-extra-file или MYSQL_DEFAULTS_FILE.

set -euo pipefail

usage() {
    cat <<'EOF'
Использование:
  collect-diagnostics.sh [--defaults-extra-file FILE] [--output-dir DIR] [--no-processlist]

Параметры:
  --defaults-extra-file FILE   Файл настроек клиента (права 600), например ~/.my.cnf
  --output-dir DIR             Каталог для результатов (по умолчанию создаётся новый)
  --no-processlist             Не собирать SHOW FULL PROCESSLIST (может содержать текст запросов)
  -h, --help                   Показать эту справку

Переменные окружения:
  MYSQL_BIN                    Путь к клиенту mysql или mariadb (по умолчанию: mysql)
  MYSQL_DEFAULTS_FILE          Альтернатива параметру --defaults-extra-file

Перед передачей результатов удали пароли, персональные данные и секреты.
EOF
}

MYSQL_BIN="${MYSQL_BIN:-mysql}"
DEFAULTS_FILE="${MYSQL_DEFAULTS_FILE:-}"
OUTPUT_DIR=""
INCLUDE_PROCESSLIST=1

while [ $# -gt 0 ]; do
    case "$1" in
        --defaults-extra-file)
            if [ $# -lt 2 ]; then
                echo "Не указан путь к файлу настроек" >&2
                exit 2
            fi
            DEFAULTS_FILE="$2"
            shift 2
            ;;
        --output-dir)
            if [ $# -lt 2 ]; then
                echo "Не указан каталог для результатов" >&2
                exit 2
            fi
            OUTPUT_DIR="$2"
            shift 2
            ;;
        --no-processlist)
            INCLUDE_PROCESSLIST=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Неизвестный параметр: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

if ! command -v "$MYSQL_BIN" >/dev/null 2>&1; then
    echo "Клиент $MYSQL_BIN не найден. Укажи MYSQL_BIN или установи клиент." >&2
    exit 1
fi

if [ -z "$OUTPUT_DIR" ]; then
    OUTPUT_DIR="mysql-diagnostics-$(date -u +%Y%m%dT%H%M%SZ)"
fi
mkdir -p "$OUTPUT_DIR"

MYSQL_ARGS=(--batch --raw --connect-timeout=5)
if [ -n "$DEFAULTS_FILE" ]; then
    if [ ! -r "$DEFAULTS_FILE" ]; then
        echo "Файл настроек не читается: $DEFAULTS_FILE" >&2
        exit 1
    fi
    MYSQL_ARGS=(--defaults-extra-file="$DEFAULTS_FILE" "${MYSQL_ARGS[@]}")
fi

run_sql() {
    local name="$1"
    local sql="$2"
    local file="$OUTPUT_DIR/$name.txt"
    {
        echo "# Запрос: $sql"
        echo "# Время (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        "$MYSQL_BIN" "${MYSQL_ARGS[@]}" -e "$sql" 2>&1 || echo "# Ошибка выполнения запроса"
    } > "$file"
    echo "Записано: $file"
}

{
    echo "Собранные сведения могут содержать текст запросов, имена баз, хостов и параметры сервера."
    echo "Перед передачей удали пароли, персональные данные, токены и секреты."
} > "$OUTPUT_DIR/README.txt"

run_sql "version" "SELECT VERSION() AS version, @@version_comment AS version_comment, @@version_compile_os AS version_compile_os, @@version_compile_machine AS version_compile_machine;"
run_sql "engines" "SHOW ENGINES;"
run_sql "databases" "SHOW DATABASES;"
run_sql "variables" "SHOW GLOBAL VARIABLES;"
run_sql "status" "SHOW GLOBAL STATUS;"
run_sql "innodb_status" "SHOW ENGINE INNODB STATUS\G"
run_sql "innodb_version" "SELECT @@innodb_version AS innodb_version;"
run_sql "replica_status" "SHOW REPLICA STATUS\G"
run_sql "slave_status" "SHOW SLAVE STATUS\G"
run_sql "binary_logs" "SHOW BINARY LOGS;"
run_sql "table_sizes" "SELECT table_schema, table_name, engine, table_rows, data_length, index_length FROM information_schema.tables WHERE table_schema NOT IN ('mysql','information_schema','performance_schema','sys') ORDER BY data_length + index_length DESC LIMIT 50;"
run_sql "open_tables" "SHOW OPEN TABLES WHERE In_use > 0;"
run_sql "innodb_trx" "SELECT trx_id, trx_state, trx_started, trx_mysql_thread_id, trx_rows_locked, trx_rows_modified, trx_query FROM information_schema.innodb_trx ORDER BY trx_started;"

if [ "$INCLUDE_PROCESSLIST" -eq 1 ]; then
    run_sql "processlist" "SHOW FULL PROCESSLIST;"
fi

{
    echo "# Время (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo
    echo "## uname"
    uname -a 2>&1 || true
    echo
    echo "## uptime"
    uptime 2>&1 || true
    echo
    echo "## df"
    df -h 2>&1 || true
    echo
    if command -v free >/dev/null 2>&1; then
        echo "## free -m"
        free -m 2>&1 || true
        echo
    fi
    if command -v vmstat >/dev/null 2>&1; then
        echo "## vmstat 1 3"
        vmstat 1 3 2>&1 || true
        echo
    fi
    if command -v iostat >/dev/null 2>&1; then
        echo "## iostat -xz 1 2"
        iostat -xz 1 2 2>&1 || true
        echo
    fi
} > "$OUTPUT_DIR/os.txt"

echo "Записано: $OUTPUT_DIR/os.txt"
echo "Готово. Каталог: $OUTPUT_DIR"
