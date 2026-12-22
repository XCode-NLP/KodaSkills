# Работа с базами данных в Rust

Руководство по `sqlx`, `diesel`, `sea-orm`, пулу соединений, транзакциям, миграциям и безопасности запросов. Выбирай библиотеку по проекту: `sqlx` — асинхронный и близкий к SQL, `diesel` — синхронный ORM с проверкой схемы, `sea-orm` — асинхронный ORM.

## Выбор библиотеки

| Библиотека | Модель | Когда подходит |
|---|---|---|
| `sqlx` | асинхронные запросы, проверка SQL на этапе компиляции (опционально) | `tokio`, явный SQL, PostgreSQL/MySQL/SQLite |
| `diesel` | синхронный ORM и query builder | синхронные сервисы, строгая схема, зрелый проект |
| `sea-orm` | асинхронный ORM | сущности и связи, быстрый CRUD |
| `tokio-postgres` | низкоуровневый асинхронный клиент | полный контроль над протоколом |
| `rusqlite` | синхронный SQLite | встраиваемые приложения, CLI, тесты |

Не смешивай несколько ORM в одном проекте без причины. Для сложных запросов и анализа производительности `sqlx` или чистый SQL предпочтительнее ORM.

## `sqlx`: подключение и пул

```rust
use sqlx::postgres::PgPoolOptions;
use std::time::Duration;

let pool = PgPoolOptions::new()
    .max_connections(10)
    .min_connections(1)
    .acquire_timeout(Duration::from_secs(5))
    .idle_timeout(Duration::from_secs(600))
    .max_lifetime(Duration::from_secs(1800))
    .connect(&database_url)
    .await?;
```

- Строку подключения бери из переменной окружения или секрет-менеджера, не из кода и не из `Cargo.toml`.
- `max_connections` согласуй с лимитом БД и числом экземпляров приложения; слишком большой пул исчерпывает соединения сервера.
- Задавай `acquire_timeout`, `idle_timeout`, `max_lifetime`; без них пул может держать мёртвые соединения.
- `PgPoolOptions::test_before_acquire(true)` помогает при нестабильной сети ценой дополнительного запроса.
- Для SQLite используй `SqlitePoolOptions` и файл с `?mode=rwc`; включай `PRAGMA foreign_keys = ON`, `journal_mode = WAL`, `busy_timeout`.

## Запросы

```rust
use sqlx::FromRow;

#[derive(Debug, FromRow)]
struct User {
    id: i64,
    name: String,
}

let user: Option<User> = sqlx::query_as::<_, User>(
    "SELECT id, name FROM users WHERE id = $1",
)
.bind(user_id)
.fetch_optional(&pool)
.await?;

let count: i64 = sqlx::query_scalar("SELECT count(*) FROM users")
    .fetch_one(&pool)
    .await?;

let result = sqlx::query("UPDATE users SET name = $1 WHERE id = $2")
    .bind(&name)
    .bind(user_id)
    .execute(&pool)
    .await?;
if result.rows_affected() == 0 {
    return Err(ApiError::NotFound);
}
```

- Всегда используй параметры `$1`, `?` и `.bind(...)`; никогда не подставляй значения через `format!` и конкатенацию строк.
- Имена таблиц и колонок нельзя параметризовать: бери их только из белого списка, а не из ввода.
- Для динамических фильтров используй `sqlx::QueryBuilder`: значения — через `push_bind`, идентификаторы — только проверенные.
- `fetch_one` возвращает ошибку `RowNotFound`, если строки нет; для необязательного результата используй `fetch_optional`.
- `query_as!` и `query!` проверяют SQL на этапе компиляции и требуют `DATABASE_URL` или подготовленный кэш `.sqlx` (`cargo sqlx prepare`). В CI используй `SQLX_OFFLINE=true` и закоммиченный `.sqlx`.
- Для больших выборок используй `fetch`/`Stream` и пагинацию, а не `fetch_all` без лимита.

## Транзакции

```rust
let mut tx = pool.begin().await?;
sqlx::query("INSERT INTO orders (user_id, total) VALUES ($1, $2)")
    .bind(user_id)
    .bind(total)
    .execute(&mut *tx)
    .await?;
sqlx::query("UPDATE accounts SET balance = balance - $1 WHERE id = $2")
    .bind(total)
    .bind(account_id)
    .execute(&mut *tx)
    .await?;
tx.commit().await?;
```

- Транзакция откатывается при `Drop`, если не вызван `commit`; это защищает от забытого отката.
- Не выполняй внешние HTTP-вызовы и долгие операции внутри транзакции: она держит блокировки.
- Для конкурентных изменений используй `SELECT ... FOR UPDATE`, оптимистичную блокировку по версии или уникальные ограничения.
- Обрабатывай ошибки уникальности (`23505` в PostgreSQL) и преобразуй их в `409 Conflict`, а не в `500`.
- Для пакетных вставок используй `QueryBuilder` или `COPY` (PostgreSQL), не цикл одиночных `INSERT`.

## Миграции

```sh
cargo install --locked sqlx-cli --no-default-features --features rustls,postgres
sqlx migrate add create_users
sqlx migrate run
sqlx migrate info
```

- Миграции храни в `migrations/` с версионированными именами; применяй через `sqlx::migrate!("./migrations")` или CLI.
- Не редактируй применённые миграции: добавляй новую. Для отката используй обратную миграцию или план восстановления.
- В CI применяй миграции к чистой БД и проверяй схему; в продакшене — отдельным шагом с блокировкой, а не одновременно из всех экземпляров.
- Для `sqlx` с compile-time запросами обновляй `.sqlx` после изменения схемы: `cargo sqlx prepare`.

## `diesel`

```rust
use diesel::prelude::*;

let user = users::table
    .filter(users::id.eq(user_id))
    .select(User::as_select())
    .first::<User>(&mut conn)?;
```

- `diesel` синхронный: в асинхронном приложении вызывай его через `tokio::task::spawn_blocking` или используй отдельный пул `r2d2`.
- Схему генерируй через `diesel migration run` и `diesel print-schema`; не правь сгенерированный `schema.rs` вручную.
- Используй `Queryable`, `Selectable`, `Insertable`, `AsChangeset`; проверяй, что типы колонок соответствуют миграциям.
- Для сложных запросов применяй `diesel::sql_query` с параметрами или `QueryBuilder`; не склеивай SQL строками.
- `diesel` проверяет SQL на этапе компиляции через макросы; следи за версией и MSRV.

## `sea-orm`

- Сущности (`Entity`, `Model`, `ActiveModel`) генерируй через `sea-orm-cli` и не правь вручную без причины.
- Используй `QueryFilter`, `RelationTrait` и `find_with_related`; для сложных запросов — `find_by_statement` с `Statement::from_sql_and_values`.
- Проверяй N+1: загружай связи явно или через `select_with`.
- Миграции веди через `sea-orm-migration`; не смешивай их с ручным изменением схемы.

## Безопасность и эксплуатация

- Параметризованные запросы обязательны; проверяй права роли БД: приложению не нужны права владельца схемы.
- Секреты подключения не попадают в логи, ошибки и трассировки; `sqlx` может печатать строку подключения в `Debug` — не логируй её.
- Включай TLS для удалённой БД (`sslmode=require` или `verify-full`), не отключай проверку сертификата.
- Ограничивай размеры результатов, таймауты запросов и число соединений; для тяжёлых отчётов используй реплику только для чтения.
- Ошибки БД преобразуй на границе приложения: клиенту — общий ответ, в лог — детали с идентификатором запроса.
- Резервное копирование и восстановление проверяй на практике; миграции должны быть частью процедуры восстановления.

## Тестирование

- `sqlx::test` создаёт отдельную тестовую БД и применяет миграции; используй его для интеграционных тестов PostgreSQL.
- Для SQLite используй `sqlite::memory:` или временный файл через `tempfile`; помни, что `:memory:` с пулом требует `max_connections(1)` или `shared_cache`.
- Для `diesel` и `sea-orm` используй транзакцию с откатом в каждом тесте или отдельную схему.
- `testcontainers` поднимает реальную БД в Docker для сквозных тестов; в CI это надёжнее, чем общая тестовая база.
- Проверяй миграции с нуля: `sqlx migrate run` на пустой БД и затем тесты.

## Чек-лист

- [ ] Библиотека выбрана по проекту; пул настроен с таймаутами и лимитами.
- [ ] Все запросы параметризованы, идентификаторы — из белого списка.
- [ ] Транзакции завершаются `commit`/откатом, ошибки уникальности обрабатываются.
- [ ] Миграции версионированы, применяются отдельным шагом и проверены на чистой БД.
- [ ] Секреты подключения не в коде и не в логах; TLS и минимальные права роли настроены.
- [ ] Есть интеграционные тесты с реальной БД или `sqlx::test`.
