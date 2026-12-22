# Драйверы SQLite и настройка соединений

Материал о типичных драйверах SQLite в Python, Node.js, Go и Rust: как проверить версию, задать PRAGMA на каждом соединении, управлять транзакциями и пулом.

## Общие правила

- Версия SQLite зависит от драйвера: `better-sqlite3`, `rusqlite` с возможностью `bundled`, `mattn/go-sqlite3` и `modernc.org/sqlite` собирают свою библиотеку. Проверяй версию через запрос `SELECT sqlite_version()` на открытом соединении, а не только через `sqlite3 --version`.
- `PRAGMA journal_mode=WAL` — свойство базы и сохраняется между соединениями. `PRAGMA foreign_keys`, `busy_timeout`, `synchronous`, `cache_size`, `mmap_size`, `trusted_schema`, `temp_store` — настройки конкретного соединения. В пуле соединений их нужно применять к каждому новому соединению.
- Для записи используй одного писателя и `BEGIN IMMEDIATE`; для чтения — отдельные соединения или пул. Не дели одно соединение между потоками без синхронизации.
- Значения передавай только через параметры подготовленных выражений. Имена таблиц и столбцов бери из белого списка.
- Проверяй расширенные коды ошибок (`SQLITE_BUSY`, `SQLITE_BUSY_SNAPSHOT`, `SQLITE_CONSTRAINT_*` и другие) и обрабатывай `SQLITE_BUSY` повтором с откатом.

## Python `sqlite3`

Модуль входит в стандартную библиотеку и использует SQLite, с которым собран Python.

```python
import sqlite3

print("SQLite:", sqlite3.sqlite_version)

con = sqlite3.connect("app.db", timeout=5.0)
con.execute("PRAGMA journal_mode = WAL").fetchone()
con.execute("PRAGMA busy_timeout = 5000")
con.execute("PRAGMA foreign_keys = ON")
con.execute("PRAGMA trusted_schema = OFF")
con.execute("PRAGMA synchronous = NORMAL")
```

Управление транзакциями:

- до Python 3.12 используется `isolation_level`: по умолчанию `"DEFERRED"`, при этом `INSERT`/`UPDATE`/`DELETE` неявно начинают транзакцию, а `commit()`/`rollback()` завершают её; `isolation_level=None` отключает неявные транзакции и оставляет ручной `BEGIN`/`COMMIT`;
- в Python 3.12+ параметр `autocommit` позволяет выбрать `False` (рекомендуемый режим, совместимый с PEP 249), `True` (режим автокоммита SQLite) или `sqlite3.LEGACY_TRANSACTION_CONTROL` (старое поведение через `isolation_level`);
- `with con:` коммитит при успехе и откатывает при исключении, но не закрывает соединение; закрывай его явно или через `contextlib.closing`;
- для ручной транзакции записи выполняй `con.execute("BEGIN IMMEDIATE")`, затем операции и `con.execute("COMMIT")`.

Другие возможности:

- `con.executemany(sql, params)` — пакетная вставка в одной транзакции;
- `con.executescript(sql)` — несколько операторов без параметров; только для доверенного SQL;
- `con.backup(dst)` — онлайн-копия;
- `con.iterdump()` — текстовый дамп;
- `con.set_trace_callback(fn)`, `con.set_progress_handler(fn, n)`, `con.set_authorizer(fn)` — трассировка, прерывание и ограничения;
- `con.blobopen(...)` — пошаговый BLOB-ввод-вывод;
- `check_same_thread=False` разрешает использовать соединение в разных потоках, но сериализацию запросов обеспечивает приложение; `sqlite3.threadsafety` показывает уровень потокобезопасности сборки.

## Node.js: `better-sqlite3`

Синхронный драйвер с собственным экземпляром SQLite.

```js
const Database = require("better-sqlite3");

const db = new Database("app.db", { timeout: 5000 });
db.pragma("journal_mode = WAL");
db.pragma("busy_timeout = 5000");
db.pragma("foreign_keys = ON");
db.pragma("trusted_schema = OFF");
db.pragma("synchronous = NORMAL");

const insert = db.prepare("INSERT INTO orders(user_id, total) VALUES (?, ?)");
const insertMany = db.transaction((rows) => {
    for (const row of rows) insert.run(row.user_id, row.total);
});
insertMany.immediate(rows);
```

- `db.pragma()` возвращает строки результата; опция `{ simple: true }` возвращает первое значение первой строки;
- `db.transaction(fn)` создаёт обёртку с `BEGIN`/`COMMIT`/`ROLLBACK`; варианты `.deferred`, `.immediate`, `.exclusive` задают режим `BEGIN`; вложенные вызовы используют `SAVEPOINT`;
- не смешивай ручные `BEGIN`/`COMMIT` с транзакционными обёртками и не используй асинхронные функции внутри `db.transaction`;
- `db.explain("QUERY PLAN SELECT ...")` возвращает план запроса, `db.explain("SELECT ...")` — байт-код;
- `db.backup(path, { progress })` возвращает объект Promise; `db.serialize()` возвращает буфер базы;
- `verbose` в опциях конструктора получает текст каждого SQL;
- `db.loadExtension(...)` загружает расширение;
- ошибки имеют код `SQLITE_*`; проверяй `err.code`.

## Node.js: `node:sqlite`

Встроенный модуль Node.js (доступен с версии 22.5.0, в разных версиях имеет статус экспериментального или кандидата на выпуск; проверь версию Node.js и документацию).

```js
import { Database } from "node:sqlite";

const db = new Database("app.db", { timeout: 5000 });
db.exec("PRAGMA journal_mode = WAL");
db.exec("PRAGMA busy_timeout = 5000");
db.exec("PRAGMA trusted_schema = OFF");

const insert = db.prepare("INSERT INTO orders(user_id, total) VALUES (?, ?)");
insert.run(1, 100);

db.exec("BEGIN IMMEDIATE");
try {
    insert.run(2, 200);
    db.exec("COMMIT");
} catch (err) {
    if (db.isTransaction) db.exec("ROLLBACK");
    throw err;
}
```

- `enableForeignKeyConstraints` по умолчанию `true` (проверь версию и поведение своего Node.js);
- `timeout` по умолчанию `0`; задавай его явно или выполняй `PRAGMA busy_timeout`;
- `allowExtension` по умолчанию `false`;
- `defensive` включает защитный режим (в новых версиях по умолчанию включён);
- `limits` задаёт лимиты SQLite на соединение;
- числа JavaScript записываются как `REAL`; для `INTEGER` без аффинности используй `BigInt` и опцию `readBigInts`, если нужны 64-битные значения;
- `backup(sourceDb, path, options)` — асинхронная функция резервного копирования;
- `database.isTransaction` показывает, открыта ли транзакция;
- `DatabaseSync` — устаревший псевдоним `Database`.

## Go: `mattn/go-sqlite3`

Требует CGO и компилятора C. Драйвер называется `sqlite3`.

```go
import (
    "context"
    "database/sql"

    _ "github.com/mattn/go-sqlite3"
)

db, err := sql.Open(
    "sqlite3",
    "file:app.db?_journal_mode=WAL&_busy_timeout=5000&_foreign_keys=on&_txlock=immediate",
)
if err != nil {
    return err
}
defer db.Close()

db.SetMaxOpenConns(1) // если это пул только для записи
var id int64
err = db.QueryRowContext(
    context.Background(),
    "INSERT INTO orders(user_id, total) VALUES (?, ?) RETURNING id",
    1, 100,
).Scan(&id)
```

- параметры DSN: `_journal_mode=WAL`, `_busy_timeout=5000`, `_foreign_keys=on`, `_txlock=immediate`, `_cache_size=-65536`, `_synchronous=NORMAL`, `_loc=auto` и другие (смотри README драйвера);
- `database/sql` — пул соединений; `SetMaxOpenConns` и `SetMaxIdleConns` ограничивают его размер;
- настройки соединения, заданные через `db.Exec("PRAGMA ...")`, действуют только на то физическое соединение, которое выполнило запрос. Для всех соединений задавай их в DSN или через хук драйвера;
- `_txlock=immediate` заставляет `BeginTx` использовать `BEGIN IMMEDIATE`;
- `db.BeginTx(ctx, nil)` даёт транзакцию с режимом из DSN; не используй одно `*sql.Conn` из разных горутин;
- для параллельного чтения можно держать отдельный `*sql.DB` для записи с одним соединением и отдельный пул для чтения.

## Go: `modernc.org/sqlite`

Чистый Go без CGO. Драйвер называется `sqlite`.

```go
import (
    "database/sql"

    _ "modernc.org/sqlite"
)

db, err := sql.Open(
    "sqlite",
    "file:app.db?_pragma=journal_mode(WAL)&_pragma=busy_timeout(5000)&_pragma=foreign_keys(1)&_pragma=trusted_schema(0)&_txlock=immediate",
)
if err != nil {
    return err
}
defer db.Close()

db.SetMaxOpenConns(1)
```

- `_pragma=name(value)` задаёт PRAGMA; может повторяться;
- `_txlock=immediate` задаёт режим транзакции по умолчанию для `BeginTx`;
- `_defensive=1` включает защитный режим;
- `_busy_timeout`, `_journal_mode`, `_foreign_keys`, `_synchronous` и другие сокращённые ключи поддерживаются для совместимости с `mattn/go-sqlite3`;
- `_pragma` выполняется как SQL с добавленным `PRAGMA` и без валидации; если DSN не является константой, включи `sqlite.StrictPragmas(true)`, чтобы запретить несколько операторов в одном значении;
- `NewConnector` и `RegisterConnectionHook` позволяют настроить каждое открываемое соединение, включая авторизатор и трассировку;
- `database/sql` — пул; ограничивай его и помни, что у каждого соединения свой кэш страниц и память;
- `mode=ro` в URI открывает базу только для чтения; `mode=memory` — базу в памяти.

## Rust `rusqlite`

Крейт `rusqlite`; с возможностью `bundled` собирает собственную версию SQLite.

```rust
use rusqlite::{Connection, TransactionBehavior};
use std::time::Duration;

let mut conn = Connection::open("app.db")?;
conn.pragma_update(None, "journal_mode", "WAL")?;
conn.busy_timeout(Duration::from_secs(5))?;
conn.pragma_update(None, "foreign_keys", "ON")?;
conn.pragma_update(None, "trusted_schema", "OFF")?;
conn.pragma_update(None, "synchronous", "NORMAL")?;

let tx = conn.transaction_with_behavior(TransactionBehavior::Immediate)?;
tx.execute("INSERT INTO orders(user_id, total) VALUES (?1, ?2)", (1, 100))?;
tx.commit()?;
```

- `Connection::transaction()` начинает транзакцию с режимом `DEFERRED`; `transaction_with_behavior(TransactionBehavior::Immediate)` — с `BEGIN IMMEDIATE`;
- транзакция откатывается при `Drop`, если не вызван `commit()`;
- `prepare_cached` кэширует подготовленные выражения; включи возможность `cache` при необходимости;
- `Connection::open_with_flags` позволяет открыть базу только для чтения;
- `busy_timeout` по умолчанию в новых версиях `rusqlite` равен 5000 мс, но задавай его явно;
- для резервного копирования включи возможность `backup` и используй API модуля `rusqlite::backup` или метод `Connection::backup`;
- `Connection` не является `Sync`; для пула используй внешние крейты пула или отдельные соединения на поток;
- ошибки `rusqlite::Error::SqliteFailure` содержат код и расширенный код SQLite.

## Проверка версии и параметров из кода

Для любого драйвера полезно один раз при старте приложения записать в журнал:

```sql
SELECT sqlite_version(), sqlite_source_id();
PRAGMA compile_options;
PRAGMA journal_mode;
PRAGMA foreign_keys;
PRAGMA busy_timeout;
PRAGMA synchronous;
```

Сравни эти значения с ожидаемыми и с системным клиентом. Если версия драйвера старая, обновление зависимости может дать новые возможности и исправления безопасности, но требует проверки совместимости схемы и поведения.
