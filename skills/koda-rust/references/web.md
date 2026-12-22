# Веб-приложения на Rust: API и веб-интерфейс

Руководство по созданию веб-приложения целиком: выбор стека, структура проекта, HTTP API, серверный веб-интерфейс, статика, безопасность, тестирование и сборка. Детали асинхронности — в [руководстве по асинхронности](async.md), работа с БД — в [руководстве по базам данных](database.md), аудит — в [руководстве по безопасности](security.md).

## Выбор типа приложения

| Тип | Когда подходит | Основа |
|---|---|---|
| Только API | мобильный клиент, SPA, интеграция с другими сервисами | `axum` + `tokio` |
| Серверный веб-интерфейс (SSR) | админка, внутренний инструмент, форма, простая страница | `axum` + шаблонизатор (`askama`, `minijinja`, `tera`) |
| API и веб-интерфейс вместе | панель управления с формой и внешним API | один сервер, префиксы `/api/...` и `/` |
| SPA + API | богатый интерфейс, отдельная команда фронтенда | Rust API + статика SPA или отдельный фронтенд-сервер |

Правила выбора:

- `axum` — основной выбор для новых проектов: он построен на `tokio`, `tower` и `hyper`, хорошо компонуется с middleware и не навязывает макросы. `actix-web`, `poem`, `rocket` допустимы, если уже используются в проекте.
- Не смешивай несколько веб-фреймворков в одном приложении. `tower`-слои работают с `axum` и `hyper`, но не с `actix-web`.
- Не подключай SPA-фреймворк ради одной формы: серверный HTML проще, быстрее и не требует отдельной сборки.
- Если интерфейс и API живут в одном бинарнике, разделяй их префиксами: `/api/...` и `/`, `/static/...`.

## Структура проекта

```
.
├── src/
│   ├── main.rs          # тонкая точка входа
│   ├── lib.rs           # сборка приложения для тестов
│   ├── config.rs        # разбор и проверка конфигурации
│   ├── state.rs         # общее состояние (пул БД, настройки)
│   ├── error.rs         # ApiError и IntoResponse
│   ├── api/
│   │   ├── mod.rs       # маршруты /api/v1
│   │   └── items.rs     # обработчики
│   └── web/
│       ├── mod.rs       # страницы и статика
│       └── templates/
├── migrations/
├── static/
├── Cargo.toml
└── Cargo.lock
```

- `main.rs` только читает конфигурацию, настраивает логирование, собирает состояние и запускает сервер.
- Логику маршрутов и тесты удобно держать в `lib.rs` и модулях: `app(state)` возвращает `Router`, который можно проверить через `tower::ServiceExt::oneshot`.
- Слои: обработчик → сервис → хранилище. Обработчик разбирает запрос и формирует ответ, сервис содержит правила, хранилище — SQL.
- Зависимости передавай через состояние (`State<AppState>`), а не через глобальные переменные. `AppState` должен быть `Clone` и дешёвым в клонировании (`Arc`, пул, настройки).
- Шаблоны и статику можно встраивать через `include_str!`/`include_bytes!` или `rust-embed`, чтобы бинарник был самодостаточным.

## Конфигурация и запуск

```rust
#[derive(Clone)]
pub struct Config {
    pub addr: String,
    pub database_url: String,
}

impl Config {
    pub fn from_env() -> anyhow::Result<Self> {
        let database_url = std::env::var("DATABASE_URL")
            .map_err(|_| anyhow::anyhow!("не задана переменная DATABASE_URL"))?;
        Ok(Self {
            addr: std::env::var("ADDR").unwrap_or_else(|_| "127.0.0.1:8080".into()),
            database_url,
        })
    }
}
```

- Секреты и строки подключения бери из переменных окружения или файла с правами `0600`; не коммить `.env`, не логируй значения и не выводи их в `/healthz`.
- Проверяй конфигурацию при старте и падай с понятной ошибкой, а не при первом запросе.
- Для сложной конфигурации используй `figment` или `config` с явным порядком источников: аргументы → окружение → файл → значения по умолчанию.
- Не используй `panic!` для ожидаемых ошибок конфигурации — возвращай ошибку и код выхода `1`.

```rust
#[tokio::main]
async fn main() -> anyhow::Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(tracing_subscriber::EnvFilter::from_default_env())
        .init();

    let cfg = Config::from_env()?;
    let pool = sqlx::PgPoolOptions::new()
        .max_connections(10)
        .acquire_timeout(std::time::Duration::from_secs(5))
        .connect(&cfg.database_url)
        .await?;
    sqlx::migrate!("./migrations").run(&pool).await?;

    let state = AppState { pool };
    let app = app(state);

    let listener = tokio::net::TcpListener::bind(&cfg.addr).await?;
    tracing::info!(addr = %cfg.addr, "server started");

    axum::serve(listener, app)
        .with_graceful_shutdown(shutdown_signal())
        .await?;
    Ok(())
}

async fn shutdown_signal() {
    let ctrl_c = async {
        tokio::signal::ctrl_c()
            .await
            .expect("не удалось подписаться на Ctrl+C");
    };

    #[cfg(unix)]
    let terminate = async {
        tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
            .expect("не удалось подписаться на SIGTERM")
            .recv()
            .await;
    };

    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();

    tokio::select! {
        _ = ctrl_c => {},
        _ = terminate => {},
    }
}
```

- Всегда задавай таймауты и лимиты: `tower_http::timeout::TimeoutLayer`, `RequestBodyLimitLayer`, `DefaultBodyLimit`.
- Плавное завершение: по сигналу перестань принимать новые соединения, дождись активных запросов с таймаутом, затем отмени фоновые задачи.
- `/healthz` и `/readyz` держи минимальными: первый отвечает, что процесс жив, второй проверяет готовность зависимостей и не раскрывает детали наружу.

## Маршруты и состояние

```rust
use axum::{Router, routing::get};

#[derive(Clone)]
pub struct AppState {
    pub pool: sqlx::PgPool,
}

pub fn app(state: AppState) -> Router {
    Router::new()
        .route("/healthz", get(healthz))
        .nest("/api/v1", api_routes())
        .with_state(state)
}

fn api_routes() -> Router<AppState> {
    Router::new()
        .route("/items", get(list_items).post(create_item))
        .route("/items/{id}", get(get_item))
        .fallback(api_not_found)
}

async fn healthz() -> &'static str {
    "ok"
}
```

- Версионируй API префиксом `/api/v1`; ломающие изменения выноси в `/api/v2`, а не меняй смысл существующего пути.
- `Router::nest` сохраняет префикс; `fallback` для `/api/` возвращает JSON `404`, а не HTML SPA.
- Извлекатели `State`, `Path`, `Query`, `Json`, `Form` проверяют вход; ошибки извлечения преобразуй в единый формат ошибки.
- Для маршрутов с общим состоянием используй `with_state`; не храни `AppState` в глобальной `static`.
- Ограничивай размер тела через `DefaultBodyLimit::max(...)` и `RequestBodyLimitLayer`; для загрузок задавай отдельный лимит.
- Для middleware используй `tower::ServiceBuilder` и `tower-http`: `TraceLayer`, `CorsLayer`, `CompressionLayer`, `TimeoutLayer`, `SetRequestIdLayer`, `PropagateRequestIdLayer`, `CatchPanicLayer`.
- Порядок слоёв должен быть явным: восстановление после паники снаружи, затем логирование, CORS, лимиты, таймауты, аутентификация.

## JSON API и ошибки

```rust
use axum::response::{IntoResponse, Response};
use axum::http::StatusCode;
use serde::Serialize;

#[derive(Debug, thiserror::Error)]
pub enum ApiError {
    #[error("не найдено")]
    NotFound,
    #[error("некорректный запрос: {0}")]
    BadRequest(String),
    #[error("внутренняя ошибка")]
    Internal(#[from] anyhow::Error),
}

#[derive(Serialize)]
struct Problem {
    code: &'static str,
    message: String,
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let (status, code, message) = match self {
            ApiError::NotFound => (StatusCode::NOT_FOUND, "not_found", "Ресурс не найден".to_string()),
            ApiError::BadRequest(msg) => (StatusCode::UNPROCESSABLE_ENTITY, "validation_error", msg),
            ApiError::Internal(err) => {
                tracing::error!(error = ?err, "internal error");
                (StatusCode::INTERNAL_SERVER_ERROR, "internal_error", "Внутренняя ошибка".to_string())
            }
        };
        (status, axum::Json(Problem { code, message })).into_response()
    }
}
```

- Единый формат ошибки: `code`, `message`; клиенту не отдавай SQL, пути, стек и внутренние адреса.
- Коды: `400` — синтаксис, `401` — нет входа, `403` — нет прав, `404` — нет объекта, `409` — конфликт, `422` — ошибка валидации, `429` — превышен лимит, `500` — внутренняя ошибка.
- Для JSON-запросов используй `#[serde(deny_unknown_fields)]`, если клиент не должен присылать лишние поля; ограничивай размер и глубину вложенности.
- Для валидации используй `garde` или `validator`; ошибки валидации возвращай в структурированном виде.
- Для потоковых ответов (SSE) используй `axum::response::sse::{Event, Sse}` и `tokio_stream`; проверяй отмену клиента. WebSocket — `axum::extract::ws::WebSocketUpgrade`, проверяй `Origin` при апгрейде.
- Для OpenAPI используй `utoipa` или `aide` и держи спецификацию синхронной с обработчиками; не описывай API вручную отдельно от кода.

## Серверный веб-интерфейс

```rust
use askama::Template;

#[derive(Template)]
#[template(path = "index.html")]
struct IndexTemplate {
    title: String,
}

async fn index() -> Result<axum::response::Html<String>, ApiError> {
    let page = IndexTemplate { title: "Главная".into() };
    Ok(axum::response::Html(page.render().map_err(|e| ApiError::Internal(e.into()))?))
}
```

Шаблон `templates/index.html`:

```html
<!doctype html>
<html lang="ru">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{ title }}</title>
    <link rel="stylesheet" href="/static/app.css">
</head>
<body>
    <main>
        <h1>{{ title }}</h1>
    </main>
</body>
</html>
```

- Для HTML используй шаблонизатор с автоэкранированием: `askama` (проверка на этапе компиляции), `minijinja`, `tera`. Не собирай HTML конкатенацией строк и не отключай экранирование без причины.
- Загружай шаблоны один раз при старте или на этапе компиляции; не читай файлы шаблонов на каждый запрос.
- Не передавай в шаблон секреты, токены и лишние поля модели: в шаблон попадает только то, что нужно странице.
- Формы отправляй методом `POST` и после успешной обработки делай редирект на `GET` (Post/Redirect/Get), чтобы обновление страницы не повторяло действие.
- Для форм с куками добавляй защиту от CSRF: токен в сессии и скрытое поле, проверка на сервере, либо middleware с проверкой `Origin`/`Sec-Fetch-Site`. Куки сессии — `HttpOnly`, `Secure`, `SameSite=Lax` или `Strict`.
- Не храни токены аутентификации в `localStorage`; сессию держи в `HttpOnly`-куке с серверным хранилищем (`tower-sessions`) или подписанной кукой без секретов.
- Статику отдавай через `tower_http::services::ServeDir` с `Cache-Control` и версионированием имён файлов; для SPA отдавай `index.html` на неизвестные пути, кроме `/api/` и `/static/`.
- Если фронтенд на React/Vue, он собирается отдельно, а Rust отдаёт статику и API. Не смешивай серверные шаблоны и SPA в одном разделе без причины.
- Соблюдай доступность: семантические элементы, подписи к полям, видимый фокус, контраст, `lang` у `<html>`.

## Аутентификация и сессии

- Пароли хэшируй через `argon2` (Argon2id) с уникальной солью; не используй MD5, SHA-1 и простые хэши.
- Сессии — случайный идентификатор из `getrandom`/`OsRng`, храни на сервере (Redis, БД) или в подписанной куке; срок действия ограничивай.
- JWT проверяй полностью: подпись, алгоритм из белого списка, `exp`, `nbf`, `aud`, `iss`. Не доверяй полю `alg` из токена и не используй режим декодирования без проверки.
- Для API-токенов и ключей используй сравнение за постоянное время (`subtle`) и хэширование при хранении.
- Ограничивай частоту входа и чувствительных эндпоинтов (`tower_governor` или собственный слой с хранилищем).
- Авторизацию проверяй на каждом объекте (IDOR), а не только факт входа.
- Выход из системы должен инвалидировать сессию на сервере, а не только удалять куку.

## Безопасность

Подробный процесс — в [руководстве по безопасности](security.md). Минимальный набор для веб-приложения:

- Заголовки безопасности: `Content-Security-Policy` без `unsafe-inline` по умолчанию, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `X-Frame-Options: DENY` или `frame-ancestors`, `Strict-Transport-Security` за TLS.
- CORS — явный белый список источников; `*` вместе с учётными данными запрещён.
- Ограничение частоты, таймауты, лимиты тела и размера ответа.
- Параметризованные SQL-запросы, проверка прав на каждом объекте, защита от SSRF при запросах по пользовательским адресам.
- Загрузки файлов: лимит размера, проверка содержимого по сигнатурам, случайное имя, хранение вне корня веб-сервера, отдача через обработчик с проверкой прав и `Content-Disposition: attachment`.
- `pprof`, `/debug`, метрики и административные эндпоинты не выставляй в публичную сеть; для них отдельный порт или аутентификация.
- Логи без паролей, токенов, кук и тел запросов с секретами; ошибки клиенту без внутренних деталей.
- TLS завершай на сервере или обратном прокси; для внутренних сертификатов добавляй корневой сертификат в доверенные, а не отключай проверку.

## Тестирование

```rust
use axum::body::Body;
use axum::http::{Request, StatusCode};
use tower::ServiceExt;

#[tokio::test]
async fn healthz_returns_ok() {
    let app = app(AppState { /* тестовое состояние */ });
    let response = app
        .oneshot(Request::builder().uri("/healthz").body(Body::empty()).unwrap())
        .await
        .unwrap();
    assert_eq!(response.status(), StatusCode::OK);
}
```

- `tower::ServiceExt::oneshot` позволяет тестировать `Router` без реального сокета; тело ответа читай через `axum::body::to_bytes`.
- Для сквозных сценариев поднимай сервер на `127.0.0.1:0` и используй `reqwest`.
- Проверяй коды, `Content-Type`, JSON, заголовки безопасности, лимиты тела и ошибки валидации.
- Внешние сервисы подменяй через `wiremock`/`httpmock`; БД — через `sqlx::test` или `testcontainers`.
- Шаблоны тестируй через рендер в строку и проверку экранирования пользовательских данных.
- Запускай `cargo test --workspace --all-features` и `cargo clippy -- -D warnings`.

## Сборка и запуск

```sh
cargo build --release --locked
```

- Встраивай шаблоны и статику в бинарник (`askama`, `rust-embed`, `include_str!`), если не нужен отдельный каталог статики.
- В контейнере используй многоступенчатую сборку, минимальный базовый образ и непривилегированного пользователя; порт и `ADDR` задавай явно.
- Миграции применяй отдельной командой или при старте с блокировкой, но не в каждом экземпляре одновременно.
- Для продакшена ставь перед приложением обратный прокси или балансировщик для TLS и статики, если так принято в проекте.

## Чек-лист

- [ ] Тип приложения и стек выбраны по задаче; лишних зависимостей нет.
- [ ] `main` тонкий, конфигурация проверяется при старте, секреты не в коде и не в логах.
- [ ] У сервера заданы таймауты, лимиты тела, восстановление после паники, логирование и плавное завершение.
- [ ] API версионировано, ошибки единообразны и не раскрывают внутренние детали.
- [ ] HTML строится через шаблонизатор с автоэкранированием, формы защищены от CSRF.
- [ ] Настроены заголовки безопасности, CORS, ограничение частоты и проверка прав.
- [ ] Есть тесты обработчиков, шаблонов и сквозных сценариев; `cargo test` и `cargo clippy` проходят.
