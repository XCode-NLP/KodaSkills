# Работа с базами данных в Go

Руководство по `database/sql`, пулу соединений, транзакциям, `sqlc` и `pgx`. Документация — в [database/sql](https://pkg.go.dev/database/sql), [sqlc](https://docs.sqlc.dev/) и [pgx](https://pkg.go.dev/github.com/jackc/pgx/v5).

## Шаг 1. Подключение и пул соединений

```go
import (
    "context"
    "database/sql"
    "fmt"
    "time"

    _ "github.com/jackc/pgx/v5/stdlib"
)

func openDB(ctx context.Context, dsn string) (*sql.DB, error) {
    db, err := sql.Open("pgx", dsn)
    if err != nil {
        return nil, fmt.Errorf("open db: %w", err)
    }
    db.SetMaxOpenConns(25)
    db.SetMaxIdleConns(25)
    db.SetConnMaxLifetime(5 * time.Minute)
    db.SetConnMaxIdleTime(1 * time.Minute)

    pingCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
    defer cancel()
    if err := db.PingContext(pingCtx); err != nil {
        db.Close()
        return nil, fmt.Errorf("ping db: %w", err)
    }
    return db, nil
}
```

- `sql.Open` не устанавливает соединение; проверяй доступность через `PingContext`.
- Драйвер подключай пустым импортом: `pgx/v5/stdlib` для PostgreSQL, `github.com/go-sql-driver/mysql` для MySQL, `modernc.org/sqlite` для SQLite.
- `*sql.DB` безопасен для конкурентного использования, `*sql.Tx` и `*sql.Rows` — нет.
- Размер пула подбирай под лимит соединений СУБД (`max_connections` в PostgreSQL) с учётом числа реплик приложения. Не оставляй `SetMaxOpenConns(0)` без ограничения в продакшене.
- Следи за `db.Stats()`: `OpenConnections`, `InUse`, `Idle`, `WaitCount`, `WaitDuration`.

## Шаг 2. Запросы без инъекций

```go
func listUsers(ctx context.Context, db *sql.DB, tenantID string, limit int) ([]User, error) {
    rows, err := db.QueryContext(ctx,
        `SELECT id, name FROM users WHERE tenant_id = $1 ORDER BY id LIMIT $2`,
        tenantID, limit,
    )
    if err != nil {
        return nil, fmt.Errorf("query users: %w", err)
    }
    defer rows.Close()

    var users []User
    for rows.Next() {
        var u User
        if err := rows.Scan(&u.ID, &u.Name); err != nil {
            return nil, fmt.Errorf("scan user: %w", err)
        }
        users = append(users, u)
    }
    if err := rows.Err(); err != nil {
        return nil, fmt.Errorf("iterate users: %w", err)
    }
    return users, nil
}
```

- Всегда используй `QueryContext`, `QueryRowContext`, `ExecContext` с параметрами-заглушками. Плейсхолдеры зависят от драйвера: `$1` в PostgreSQL, `?` в MySQL и SQLite.
- Никогда не вставляй значения в SQL через `fmt.Sprintf` или конкатенацию. Имена таблиц и колонок, если они меняются, пропускай через строгий белый список.
- Всегда закрывай `rows` (`defer rows.Close()`) и проверяй `rows.Err()` после цикла.
- `sql.ErrNoRows` обрабатывай явно; для `NULL` используй `sql.NullString`, `sql.NullInt64` или указатели с обоснованием.
- Каждому запросу задавай контекст с таймаутом: `context.WithTimeout`.

## Шаг 3. Транзакции

```go
func transfer(ctx context.Context, db *sql.DB, from, to string, amount int64) error {
    tx, err := db.BeginTx(ctx, &sql.TxOptions{Isolation: sql.LevelReadCommitted})
    if err != nil {
        return fmt.Errorf("begin tx: %w", err)
    }
    defer tx.Rollback() // после Commit вернёт sql.ErrTxDone — игнорируй

    if _, err := tx.ExecContext(ctx,
        `UPDATE accounts SET balance = balance - $1 WHERE id = $2`, amount, from); err != nil {
        return fmt.Errorf("debit: %w", err)
    }
    if _, err := tx.ExecContext(ctx,
        `UPDATE accounts SET balance = balance + $1 WHERE id = $2`, amount, to); err != nil {
        return fmt.Errorf("credit: %w", err)
    }
    if err := tx.Commit(); err != nil {
        return fmt.Errorf("commit tx: %w", err)
    }
    return nil
}
```

- Не выполняй в транзакции долгие вычисления и сетевые вызовы: держи её короткой.
- Ошибки сериализации и взаимной блокировки (`serialization_failure`, `deadlock_detected`) обрабатывай повтором на уровне вызывающего кода с ограниченным числом попыток.
- Для чтения только данных указывай `ReadOnly: true` и подходящий уровень изоляции.

## Шаг 4. sqlc

Если проект использует `sqlc`, описывай запросы в `.sql`-файлах с комментариями-аннотациями и генерируй типизированный код:

```yaml
version: "2"
sql:
  - engine: "postgresql"
    queries: "internal/db/queries"
    schema: "migrations"
    gen:
      go:
        package: "dbgen"
        out: "internal/db/dbgen"
```

```sql
-- name: GetUser :one
SELECT id, name FROM users WHERE id = $1;

-- name: ListUsers :many
SELECT id, name FROM users ORDER BY id LIMIT $1 OFFSET $2;
```

- Команда генерации: `sqlc generate`; проверяй сгенерированный код в диффе, не правь его вручную.
- Схему бери из миграций, чтобы запросы проверялись на реальной структуре БД.
- Для сложных динамических фильтров используй отдельные запросы или проверенный построитель с параметрами, а не склейку строк.

## Шаг 5. pgx v5

```go
pool, err := pgxpool.New(ctx, dsn)
if err != nil {
    return nil, fmt.Errorf("pgxpool: %w", err)
}
defer pool.Close()

rows, err := pool.Query(ctx, `SELECT id, name FROM users WHERE id = $1`, id)
if err != nil {
    return nil, fmt.Errorf("query user: %w", err)
}
users, err := pgx.CollectRows(rows, pgx.RowToStructByName[User])
```

- Нативный `pgx` быстрее `database/sql` и даёт доступ к `CopyFrom`, пакетным запросам, `pgx.Tx` и типам PostgreSQL.
- Для миграции с `database/sql` используй `pgx/v5/stdlib`.
- Пул настраивай через `pgxpool.Config` (`MaxConns`, `MinConns`, `MaxConnLifetime`, `MaxConnIdleTime`, `HealthCheckPeriod`).

## Шаг 6. Миграции

- Используй инструмент, уже принятый в проекте (`golang-migrate`, `goose`, `atlas` и т.п.); не вводи второй без причины.
- Миграции версионируй и коммить, применяй в CI и на окружениях по порядку. Разрушительные изменения (удаление колонок, смена типа) сопровождай резервной копией и планом отката.
- Проверяй, что миграции идемпотентны там, где это требуется политикой проекта, и не блокируют таблицы надолго.

## Шаг 7. Тестирование БД

- Модульные тесты — на интерфейсах хранилища с фейками.
- Интеграционные тесты — против настоящей СУБД (docker compose или `testcontainers-go`), за тегом сборки `//go:build integration`.
- На каждый тест откатывай транзакцию или используй отдельную схему/базу; накатывай миграции перед прогоном.
- `go-sqlmock` применяй точечно для проверки ошибок драйвера, а не как замену интеграционным тестам.

## Безопасность

- Учётная запись БД с минимальными правами; для приложения — без `SUPERUSER` и DDL.
- TLS до СУБД включай явно (`sslmode=verify-full` в PostgreSQL), сертификаты проверяй.
- Строки подключения с паролями бери из переменных окружения или хранилища секретов, не логируй DSN и не возвращай внутренние ошибки СУБД клиенту.
- Ограничивай объём выборки (`LIMIT`) и размеры ответов, чтобы исключить исчерпание памяти.

## Чек-лист

- [ ] Пул соединений ограничен и согласован с лимитами СУБД, используется `db.Stats()`.
- [ ] Все запросы параметризованы, контексты и таймауты заданы, `rows.Close` и `rows.Err` обработаны.
- [ ] Транзакции короткие, откат гарантирован через `defer`, ошибки сериализации обрабатываются.
- [ ] Сгенерированный `sqlc`/`pgx` код соответствует запросам и миграциям.
- [ ] Интеграционные тесты запускаются отдельно и проверяют реальные запросы.
