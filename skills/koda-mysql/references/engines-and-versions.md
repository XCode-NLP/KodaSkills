# Движок, версии и отличия MySQL и MariaDB

Навык задаёт порядок определения версии и окружения, а также различия MySQL 8.x и MariaDB, которые влияют на синтаксис, настройки и диагностику.

## Шаг 1. Собери факты о сервере

Не суди о сервере по версии локального клиента. Получи сведения на целевом экземпляре:

```sql
SELECT VERSION();
SHOW VARIABLES LIKE 'version%';
SHOW VARIABLES LIKE 'version_comment';
SHOW ENGINES;
SELECT @@innodb_version;
SHOW VARIABLES LIKE 'sql_mode';
SHOW VARIABLES LIKE 'character_set_%';
SHOW VARIABLES LIKE 'collation_%';
SHOW VARIABLES LIKE 'transaction_isolation';
SHOW VARIABLES LIKE 'tx_isolation';
SHOW VARIABLES LIKE 'performance_schema';
SHOW VARIABLES LIKE 'lower_case_table_names';
SHOW VARIABLES LIKE 'log_bin';
```

Проверь также:

- версию клиента: `mysql --version`, `mariadb --version`, `mysqldump --version`;
- файлы конфигурации: `my.cnf`, `my.ini`, каталоги `conf.d`, `mysql.conf.d`, `mariadb.conf.d`; учитывай, что `SHOW VARIABLES` показывает итоговые значения, а не только файл;
- ОС, ядро, тип диска, объём ОЗУ и данных, топологию: одиночный сервер, источник и реплики, кластер (InnoDB Cluster, Galera/MariaDB Cluster);
- тип и версию пакета: дистрибутив, Docker-образ, облачный сервис, Percona Server, MariaDB Enterprise.

Версия ветки и срок поддержки меняются. Сверяй их по официальным источникам: [MySQL Release Notes](https://dev.mysql.com/doc/relnotes/mysql/), [MySQL Support](https://www.mysql.com/support/supportedplatforms/database.html), [MariaDB Releases](https://mariadb.org/download/), [MariaDB Documentation](https://mariadb.com/kb/en/documentation/). Не бери сроки окончания поддержки из этого файла.

## Шаг 2. Определи движок хранения

- **InnoDB** — основной движок транзакций, MVCC, внешних ключей и блокировок на уровне строк. Используй его для новых таблиц. Проверь, что `SHOW ENGINES` показывает `DEFAULT` у InnoDB, а существующие таблицы не остались на устаревшем движке.
- **MyISAM** — без транзакций и внешних ключей, блокировки на уровне таблицы. Встречается в старых схемах; при возможности переноси таблицы на InnoDB (`ALTER TABLE ... ENGINE=InnoDB`), учитывая блокировки и размер.
- **MEMORY** — данные в ОЗУ, без постоянного хранения, подходит только для временных или небольших служебных таблиц.
- **ARCHIVE**, **Aria**, **ColumnStore**, **MyRocks** — специализированные движки; проверь их наличие и ограничения в конкретной версии.
- Убедись, что временные таблицы и служебные схемы не создаются на неожиданном движке: `SHOW VARIABLES LIKE 'default_storage_engine';`.

## Шаг 3. Учитывай различия MySQL и MariaDB

Обе СУБД совместимы в основе SQL, но различаются в деталях. Перед использованием приёма проверь его в своей версии.

| Область | MySQL 8.x | MariaDB |
|---|---|---|
| Нумерация версий | 8.0, 8.4 LTS, инновационные выпуски 9.x | 10.x, 11.x, есть LTS-ветки |
| Кодировка по умолчанию | `utf8mb4`, сравнение `utf8mb4_0900_ai_ci` | Зависит от версии: в старых `latin1`, в новых `utf8mb4`; проверяй `SHOW VARIABLES` |
| `utf8` | Псевдоним `utf8mb3` (устаревший) | В новых версиях `utf8` — псевдоним `utf8mb3`; используй `utf8mb4` |
| JSON | Нативный тип `JSON` с двоичным хранением | `JSON` — псевдоним `LONGTEXT` с проверкой `json_valid()`; часть функций и `JSON_TABLE` зависит от версии |
| CTE и оконные функции | С 8.0 | С 10.2 |
| Функциональные индексы | С 8.0.13: `INDEX ((выражение))` | Нет отдельного синтаксиса: используй виртуальный генерируемый столбец и индекс по нему |
| Невидимые индексы | `ALTER TABLE ... ALTER INDEX ... INVISIBLE` | `ALTER TABLE ... ALTER INDEX ... IGNORED` (в новых версиях) |
| Убывающие индексы | Реально поддерживаются с 8.0 | Синтаксис `DESC` разбирается; фактическая поддержка зависит от версии |
| `EXPLAIN ANALYZE` | С 8.0.18, вывод в формате TREE | `ANALYZE SELECT ...`, `ANALYZE FORMAT=JSON`; есть `SHOW EXPLAIN FOR <id потока>` |
| Планы выполняющихся запросов | `EXPLAIN FOR CONNECTION <id>` | `SHOW EXPLAIN FOR <id потока>` |
| Блокирующее чтение с пропуском | `FOR UPDATE SKIP LOCKED`, `NOWAIT` с 8.0 | `NOWAIT` с 10.3, `SKIP LOCKED` с 10.6; проверяй версию |
| Репликация | GTID (`gtid_mode`), `CHANGE REPLICATION SOURCE TO`, `SHOW REPLICA STATUS` с 8.0.22 | GTID с доменами, `CHANGE MASTER TO`, `SHOW REPLICA STATUS` с 10.5.1, `SHOW SLAVE STATUS` |
| Аутентификация | По умолчанию `caching_sha2_password`; `mysql_native_password` устарел и отключён по умолчанию в 8.4 | По умолчанию `mysql_native_password`, есть `ed25519`, `unix_socket`, PAM |
| `performance_schema` | Включена по умолчанию | Обычно выключена по умолчанию, включается параметром `performance_schema=ON` |
| Схема `sys` | Есть | Есть в новых версиях; проверь `SHOW DATABASES LIKE 'sys'` |
| Резервное копирование | `mysqldump`, Percona XtraBackup | `mariadb-dump`, `mariadb-backup` |
| Клиент | `mysql` | `mariadb`, обычно есть псевдоним `mysql` |

### Правила совместимости

- Не используй `utf8` в новых схемах: это `utf8mb3`, который не хранит четырёхбайтовые символы. Выбирай `utf8mb4`.
- Не смешивай сравнения и сортировки разных `COLLATE`: это даёт ошибку `Illegal mix of collations` и мешает использованию индекса. Приводи тип и сравнение явно или меняй сравнение столбца/соединения.
- Проверяй `SELECT @@sql_mode;` на источнике и реплике: строгий режим (`STRICT_TRANS_TABLES`, `ONLY_FULL_GROUP_BY`, `NO_ZERO_DATE`) влияет на поведение запросов и миграций.
- Проверяй `lower_case_table_names`: значение задаётся при инициализации и влияет на регистр имён таблиц и файлов; не меняй его на работающем сервере без плана.
- Синтаксис, появившийся в MySQL 8.0, может отсутствовать в MariaDB, и наоборот. При написании универсального SQL проверяй обе целевые версии или явно фиксируй СУБД.
- Не полагайся на порядок строк без `ORDER BY`, на автоматическое преобразование типов и на неявное поведение `GROUP BY`.

## Шаг 4. Системные схемы и представления

- **`information_schema`** — метаданные таблиц, столбцов, индексов, процессов, привилегий. В MySQL 8.0 статистика таблиц кэшируется (`information_schema_stats_expiry`), поэтому `TABLE_ROWS` может быть приблизительным и устаревшим. Для точных подсчётов используй `COUNT(*)` или оценку с оговоркой.
- **`performance_schema`** — инструменты производительности: запросы по дайджестам, ожидания, блокировки, ввод-вывод, репликация, память. Проверь `SHOW VARIABLES LIKE 'performance_schema';` и при необходимости включи её в конфигурации (для MariaDB это может быть обязательно).
- **`sys`** — удобные представления поверх `performance_schema` и `information_schema`: `sys.processlist`, `sys.statement_analysis`, `sys.statements_with_full_table_scans`, `sys.innodb_lock_waits`, `sys.schema_unused_indexes`, `sys.io_global_by_file_by_bytes`. Проверь, что схема `sys` установлена; в старых MariaDB её может не быть.
- **`mysql`** — системные таблицы пользователей, привилегий, журналов (`mysql.general_log`, `mysql.slow_log`). Не правь их напрямую без понимания последствий.

## Шаг 5. Зафиксируй окружение в отчёте

Перед любым выводом или изменением перечисли:

1. СУБД и точную версию (`SELECT VERSION()`, `@@version_comment`).
2. Движок таблиц и версию InnoDB (`SELECT @@innodb_version`).
3. ОС, ОЗУ, тип диска, размер данных и индексов.
4. Топологию репликации и роль экземпляра (`SHOW REPLICA STATUS`, `read_only`, `super_read_only`).
5. Ключевые параметры: кодировка, сравнение, `sql_mode`, буферный пул, журналы, лимит соединений.
6. Что именно проверяется: запрос, таблица, инцидент, миграция или аудит.

Без этих фактов не делай выводов о причинах проблем и не предлагай параметры наугад.
