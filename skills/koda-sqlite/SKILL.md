---
name: koda-sqlite
description: "Используй при проектировании, оптимизации и сопровождении баз SQLite: типы и схема, индексы и запросы, EXPLAIN QUERY PLAN, транзакции и блокировки, WAL и настройка параметров, резервное копирование и восстановление, безопасность и разбор проблем."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [sqlite, субд, производительность, безопасность, explain]
---

# SQLite: схема, запросы, транзакции и сопровождение

Сначала определи версию и окружение, затем открывай только нужные справочные материалы. Не меняй продуктивную базу без явного запроса, резервной копии и плана отката.

## Шаг 1. Определи версию и окружение

Проверь библиотеку SQLite именно в приложении: драйверы часто собирают собственную версию, отличную от системного клиента.

```sh
sqlite3 --version
```

```sql
SELECT sqlite_version(), sqlite_source_id();
PRAGMA compile_options;
PRAGMA journal_mode;
PRAGMA foreign_keys;
PRAGMA database_list;
```

Уточни язык и драйвер: Python `sqlite3`, Node `better-sqlite3` или `node:sqlite`, Go `mattn/go-sqlite3` или `modernc.org/sqlite`, Rust `rusqlite`. Проверь версию драйвера, способ открытия базы, пул соединений и где задаются PRAGMA для каждого соединения — см. [drivers.md](references/drivers.md).

## Маршрутизация по задачам

- **Основы, типы и аффинность, STRICT, WITHOUT ROWID, ограничения, AUTOINCREMENT, даты, JSON, FTS5, расширения** → [references/basics-and-types.md](references/basics-and-types.md).
- **Схема, ключи, индексы, миграции, представления и триггеры, VACUUM и auto_vacuum** → [references/schema-design.md](references/schema-design.md).
- **EXPLAIN QUERY PLAN, ANALYZE, медленные запросы, антипаттерны, соединения, RETURNING, UPSERT, оконные функции, пагинация** → [references/queries-and-explain.md](references/queries-and-explain.md).
- **Транзакции, блокировки, WAL, busy_timeout, SQLITE_BUSY, несколько процессов и потоков, пул соединений** → [references/transactions-and-locks.md](references/transactions-and-locks.md).
- **PRAGMA cache_size, mmap_size, temp_store, page_size, PRAGMA optimize, профилирование, реплика через копию, SSD и сетевые ФС** → [references/tuning-and-performance.md](references/tuning-and-performance.md).
- **Резервное копирование, восстановление, целостность, сбои питания, sqlite3_rsync** → [references/backup-and-reliability.md](references/backup-and-reliability.md).
- **SQL-инъекции, права на файлы, шифрование, доверенная схема, расширения, лимиты ресурсов, аудит версий** → [references/security.md](references/security.md).
- **Ошибки, сбор сведений и формат отчёта** → [references/troubleshooting.md](references/troubleshooting.md).

## Ключевые правила

- Передавай значения только через подготовленные выражения; имена таблиц и столбцов бери из белого списка.
- Включай `PRAGMA foreign_keys=ON` на каждом соединении, если схема использует внешние ключи: по умолчанию ограничения выключены.
- Для конкурентной записи используй WAL, `busy_timeout` и `BEGIN IMMEDIATE`; транзакции делай короткими, `SQLITE_BUSY` повторяй после отката с паузой.
- Не делай выводов по `SCAN` и `SEARCH` без `EXPLAIN QUERY PLAN`; сравнивай план до и после изменения, обновляй статистику через `PRAGMA optimize` или `ANALYZE`.
- `VACUUM` требует свободного места и не выполняется внутри транзакции; в WAL-режиме им нельзя изменить `page_size`.
- Резервную копию живой базы делай через `.backup`, `VACUUM INTO` или API резервного копирования, а не копированием файла; проверяй `PRAGMA integrity_check` и `PRAGMA foreign_key_check`.
- Не загружай расширения и не открывай чужие файлы базы без необходимости; для недоверенных данных используй `PRAGMA trusted_schema=OFF`, `SQLITE_DBCONFIG_DEFENSIVE` и ограничения ресурсов.
- Актуальные версии и уязвимости не бери из навыка: сверяй с [sqlite.org/docs.html](https://sqlite.org/docs.html), [sqlite.org/changes.html](https://sqlite.org/changes.html), [sqlite.org/cves.html](https://sqlite.org/cves.html), GitHub Advisories и NVD.
- Для сбора диагностики используй `scripts/collect-diagnostics.sh`; перед передачей удаляй секреты и персональные данные.

## Проверка результата

Сверь план запроса до и после изменения, замерь время и число просмотренных строк, проверь отсутствие деградации записи и размер WAL. В отчёте перечисли выполненные команды, найденные причины, внесённые изменения и риски отката.
