# Диагностические запросы PostgreSQL

Используй запросы только для чтения. Не выводи персональные данные, SQL с секретами и большие объёмы результата. Учитывай версию PostgreSQL: часть колонок и представлений меняется между выпусками.

## Версия, размер и активность

```sql
SELECT version();

SELECT
    datname,
    pg_size_pretty(pg_database_size(datname)) AS size
FROM pg_database
WHERE datallowconn
ORDER BY pg_database_size(datname) DESC;
```

```sql
SELECT
    pid,
    usename,
    application_name,
    state,
    wait_event_type,
    wait_event,
    now() - xact_start AS transaction_age,
    now() - query_start AS query_age,
    left(query, 300) AS query_preview
FROM pg_stat_activity
WHERE pid <> pg_backend_pid()
ORDER BY xact_start NULLS LAST;
```

`query_preview` может содержать чувствительные значения. Не копируй его в отчёт без необходимости.

## Блокировки

```sql
SELECT
    blocked.pid AS blocked_pid,
    blocked.usename AS blocked_user,
    blocking.pid AS blocking_pid,
    blocking.usename AS blocking_user,
    now() - blocked.xact_start AS blocked_transaction_age,
    left(blocked.query, 200) AS blocked_query,
    left(blocking.query, 200) AS blocking_query
FROM pg_stat_activity AS blocked
CROSS JOIN LATERAL unnest(pg_blocking_pids(blocked.pid)) AS blocker(pid)
JOIN pg_stat_activity AS blocking ON blocking.pid = blocker.pid;
```

Не завершай backend-процессы автоматически. Сначала определи владельца, влияние и безопасный порядок действий.

## Долгие и idle-in-transaction сессии

```sql
SELECT
    pid,
    usename,
    application_name,
    state,
    now() - xact_start AS transaction_age,
    now() - state_change AS state_age,
    left(query, 200) AS query_preview
FROM pg_stat_activity
WHERE xact_start IS NOT NULL
  AND pid <> pg_backend_pid()
  AND (
      state = 'idle in transaction'
      OR now() - xact_start > interval '5 minutes'
  )
ORDER BY xact_start;
```

## Топ запросов через pg_stat_statements

Для PostgreSQL 13+:

```sql
SELECT
    queryid,
    calls,
    round(total_exec_time::numeric, 2) AS total_ms,
    round(mean_exec_time::numeric, 2) AS mean_ms,
    rows,
    shared_blks_hit,
    shared_blks_read,
    left(query, 300) AS query_preview
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 20;
```

Если расширение не установлено или колонки отличаются, используй схему своей версии. Сортируй также по `calls`, `mean_exec_time` и чтениям. Учитывай, когда статистика сбрасывалась.

## Таблицы, dead tuples и autovacuum

```sql
SELECT
    schemaname,
    relname,
    n_live_tup,
    n_dead_tup,
    last_vacuum,
    last_autovacuum,
    last_analyze,
    last_autoanalyze,
    vacuum_count,
    autovacuum_count
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC
LIMIT 30;
```

Счётчики оценочные. Сопоставляй их с возрастом транзакций, темпом изменений, настройками autovacuum и реальным bloat.

## Размеры таблиц и индексов

```sql
SELECT
    schemaname,
    relname,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid)) AS table_size,
    pg_size_pretty(pg_indexes_size(relid)) AS indexes_size
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC
LIMIT 30;
```

## Невалидные индексы

```sql
SELECT
    n.nspname AS schema_name,
    t.relname AS table_name,
    c.relname AS index_name,
    i.indisvalid,
    i.indisready
FROM pg_index AS i
JOIN pg_class AS c ON c.oid = i.indexrelid
JOIN pg_class AS t ON t.oid = i.indrelid
JOIN pg_namespace AS n ON n.oid = t.relnamespace
WHERE n.nspname NOT IN ('pg_catalog', 'information_schema')
  AND NOT i.indisvalid;
```

Невалидный индекс мог остаться после неудачного `CREATE INDEX CONCURRENTLY`. Не удаляй его автоматически: сначала определи происхождение и влияние на ограничения.

## Политики RLS

```sql
SELECT
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd,
    qual,
    with_check
FROM pg_policies
ORDER BY schemaname, tablename, policyname;
```

```sql
SELECT
    n.nspname AS schema_name,
    c.relname AS table_name,
    c.relrowsecurity,
    c.relforcerowsecurity
FROM pg_class AS c
JOIN pg_namespace AS n ON n.oid = c.relnamespace
WHERE c.relkind = 'r'
  AND n.nspname NOT IN ('pg_catalog', 'information_schema')
ORDER BY 1, 2;
```

`relforcerowsecurity` показывает принудительное применение RLS даже к владельцу. Роли с `BYPASSRLS` и суперпользователи требуют отдельной проверки.

## Настройки по соединениям и таймаутам

```sql
SELECT name, setting, unit, source
FROM pg_settings
WHERE name IN (
    'max_connections',
    'shared_buffers',
    'work_mem',
    'maintenance_work_mem',
    'statement_timeout',
    'lock_timeout',
    'idle_in_transaction_session_timeout',
    'autovacuum',
    'track_io_timing'
)
ORDER BY name;
```

## Безопасный шаблон анализа

1. Зафиксируй окно наблюдения и параметры запроса.
2. Получи оценку плана без выполнения: `EXPLAIN`.
3. Если запрос безопасен, получи `EXPLAIN (ANALYZE, BUFFERS)`.
4. Сравни оценки строк, фактические строки, loops и buffers.
5. Проверь активность и блокировки.
6. Повтори на репрезентативной копии или безопасном наборе параметров.
7. Зафиксируй изменение плана после оптимизации.

Для записи в production не запускай `EXPLAIN ANALYZE` без явного понимания, что оператор действительно выполнится.