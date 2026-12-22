# Веб-приложения на Go: API и веб-интерфейс

Руководство по созданию веб-приложения целиком: выбор стека, структура проекта, HTTP API, серверный веб-интерфейс, статика, безопасность, тестирование и сборка. Детали `net/http` — в [руководстве по HTTP](http.md), работа с БД — в [руководстве по базам данных](database.md), аудит — в [руководстве по безопасности](security.md).

## Выбор типа приложения

| Тип | Когда подходит | Основа |
|---|---|---|
| Только API | мобильный клиент, SPA, интеграция с другими сервисами | `net/http` + `ServeMux` (Go 1.22+) или `chi` |
| Серверный веб-интерфейс (SSR) | админка, внутренний инструмент, форма, простая страница | `net/http` + `html/template` + `//go:embed` |
| API и веб-интерфейс вместе | панель управления с формой и внешним API | один `http.Server`, разные префиксы маршрутов |
| SPA + API | богатый интерфейс, отдельная команда фронтенда | Go API + статика SPA или отдельный фронтенд-сервер |

Правила выбора:

- Начинай со стандартной библиотеки. `chi` совместим с `net/http` и даёт удобные группы маршрутов и middleware; `gin`, `echo` и `fiber` подключай, только если они уже используются в проекте или нужна их экосистема. Не смешивай несколько маршрутизаторов.
- `fiber` построен на `fasthttp` и несовместим с `http.Handler` и стандартными middleware — учитывай это при выборе.
- Не подключай SPA-фреймворк ради одной формы: серверный HTML проще, быстрее и не требует отдельной сборки.
- Если интерфейс и API живут в одном бинарнике, разделяй их префиксами: `/api/...` и `/`, `/static/...`.

## Структура проекта

```
.
├── cmd/
│   └── web/
│       └── main.go          # тонкая точка входа
├── internal/
│   ├── config/              # разбор и проверка конфигурации
│   ├── httpapi/             # маршруты, обработчики и middleware API
│   ├── web/                 # шаблоны, статика и обработчики страниц
│   ├── store/               # доступ к данным
│   └── service/             # бизнес-логика
├── web/
│   ├── templates/           # HTML-шаблоны
│   └── static/              # CSS, JS, изображения
├── migrations/
├── go.mod
└── go.sum
```

- `main` только читает конфигурацию, собирает зависимости, запускает сервер и обрабатывает сигналы.
- Слои: обработчик → сервис → хранилище. Обработчик разбирает запрос и формирует ответ, сервис содержит правила, хранилище — SQL.
- Зависимости передавай через конструкторы, а не через глобальные переменные. Интерфейсы объявляй на стороне потребителя.
- Шаблоны и статику держи в `web/` и встраивай через `//go:embed`, чтобы бинарник был самодостаточным.

## Конфигурация и запуск

```go
package config

import (
    "fmt"
    "os"
    "time"
)

type Config struct {
    Addr            string
    DatabaseURL     string
    ReadTimeout     time.Duration
    WriteTimeout    time.Duration
    ShutdownTimeout time.Duration
}

func Load() (Config, error) {
    cfg := Config{
        Addr:            envOr("ADDR", ":8080"),
        DatabaseURL:     os.Getenv("DATABASE_URL"),
        ReadTimeout:     15 * time.Second,
        WriteTimeout:    30 * time.Second,
        ShutdownTimeout: 10 * time.Second,
    }
    if cfg.DatabaseURL == "" {
        return Config{}, fmt.Errorf("не задана переменная DATABASE_URL")
    }
    return cfg, nil
}

func envOr(key, fallback string) string {
    if v := os.Getenv(key); v != "" {
        return v
    }
    return fallback
}
```

- Секреты и строки подключения бери из переменных окружения или файла с правами `0600`; не коммить `.env`, не логируй значения и не выводи их в `/healthz`.
- Проверяй конфигурацию при старте и падай с понятной ошибкой, а не при первом запросе.
- Не используй `panic` для ожидаемых ошибок конфигурации — возвращай ошибку и код выхода `1`.

Точка входа `cmd/web/main.go`:

```go
package main

import (
    "context"
    "errors"
    "log/slog"
    "net/http"
    "os"
    "os/signal"
    "syscall"
    "time"

    "example.com/app/internal/config"
    "example.com/app/internal/httpapi"
)

func main() {
    logger := slog.New(slog.NewJSONHandler(os.Stdout, nil))

    cfg, err := config.Load()
    if err != nil {
        logger.Error("config", "err", err)
        os.Exit(1)
    }

    router, err := httpapi.NewRouter(logger)
    if err != nil {
        logger.Error("router", "err", err)
        os.Exit(1)
    }

    srv := &http.Server{
        Addr:              cfg.Addr,
        Handler:           router,
        ReadHeaderTimeout: 5 * time.Second,
        ReadTimeout:       cfg.ReadTimeout,
        WriteTimeout:      cfg.WriteTimeout,
        IdleTimeout:       60 * time.Second,
        ErrorLog:          slog.NewLogLogger(logger.Handler(), slog.LevelError),
    }

    ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
    defer stop()

    errCh := make(chan error, 1)
    go func() { errCh <- srv.ListenAndServe() }()
    logger.Info("server started", "addr", srv.Addr)

    select {
    case err := <-errCh:
        if err != nil && !errors.Is(err, http.ErrServerClosed) {
            logger.Error("listen failed", "err", err)
            os.Exit(1)
        }
    case <-ctx.Done():
        shutdownCtx, cancel := context.WithTimeout(context.Background(), cfg.ShutdownTimeout)
        defer cancel()
        if err := srv.Shutdown(shutdownCtx); err != nil {
            logger.Error("shutdown failed", "err", err)
            os.Exit(1)
        }
    }
}
```

- Всегда задавай таймауты сервера; без них сервер уязвим к медленным атакам.
- Останавливай фоновые задачи и воркеры по тому же сигналу, дожидаясь их завершения.
- Эндпоинты `/healthz` и `/readyz` держи минимальными: первый отвечает, что процесс жив, второй проверяет готовность зависимостей и не раскрывает детали наружу.

## Маршруты

```go
package httpapi

import (
    "log/slog"
    "net/http"

    "example.com/app/internal/web"
)

func NewRouter(logger *slog.Logger) (http.Handler, error) {
    mux := http.NewServeMux()

    mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
        w.WriteHeader(http.StatusNoContent)
    })

    mux.HandleFunc("GET /api/v1/items", listItems)
    mux.HandleFunc("POST /api/v1/items", createItem)
    mux.HandleFunc("GET /api/v1/items/{id}", getItem)
    mux.HandleFunc("/api/", func(w http.ResponseWriter, r *http.Request) {
        writeProblem(w, http.StatusNotFound, "not_found", "Маршрут не найден")
    })

    pages, err := web.NewHandler()
    if err != nil {
        return nil, err
    }
    mux.Handle("GET /", pages)

    return chain(mux, withRequestID, withRecovery(logger), withLogging(logger)), nil
}
```

- Версионируй API префиксом `/api/v1`; ломающие изменения выноси в `/api/v2`, а не меняй смысл существующего пути.
- Регистрируй конкретные маршруты раньше общего `GET /`: более специфичный шаблон `ServeMux` выбирает сам, но порядок чтения кода должен быть понятен.
- Общий `GET /` для SPA не должен перехватывать `/api/`: проверяй префикс и возвращай `404` для неизвестных API-путей.
- Методы и шаблоны задавай в `ServeMux` (Go 1.22+) или через `chi`; не разбирай метод вручную в каждом обработчике.

## HTTP API

Единый формат JSON-ответа и ошибок:

```go
type problem struct {
    Code    string `json:"code"`
    Message string `json:"message"`
}

func writeJSON(w http.ResponseWriter, status int, v any) {
    w.Header().Set("Content-Type", "application/json; charset=utf-8")
    w.WriteHeader(status)
    if err := json.NewEncoder(w).Encode(v); err != nil {
        slog.Error("encode response", "err", err)
    }
}

func writeProblem(w http.ResponseWriter, status int, code, message string) {
    writeJSON(w, status, problem{Code: code, Message: message})
}
```

Обработчик создания:

```go
func createItem(w http.ResponseWriter, r *http.Request) {
    r.Body = http.MaxBytesReader(w, r.Body, 1<<20)

    var req struct {
        Name string `json:"name"`
    }
    dec := json.NewDecoder(r.Body)
    dec.DisallowUnknownFields()
    if err := dec.Decode(&req); err != nil {
        writeProblem(w, http.StatusBadRequest, "invalid_json", "Некорректное тело запроса")
        return
    }
    if strings.TrimSpace(req.Name) == "" {
        writeProblem(w, http.StatusUnprocessableEntity, "validation_error", "Поле name обязательно")
        return
    }

    writeJSON(w, http.StatusCreated, map[string]string{"name": req.Name})
}
```

Правила API:

- Ограничивай тело через `http.MaxBytesReader`, а глубину и размер ответа — разумными лимитами. Отклоняй неизвестные поля, если клиент не должен присылать лишнее.
- Возвращай осмысленные коды: `400` — синтаксис, `401` — нет входа, `403` — нет прав, `404` — нет объекта, `409` — конфликт, `422` — ошибка валидации, `429` — превышен лимит, `500` — внутренняя ошибка.
- Клиенту отдавай обезличенное сообщение, подробности пиши в лог с идентификатором запроса. Не раскрывай SQL, пути, стеки и внутренние адреса.
- Пагинацию делай курсорной или `limit`/`offset` с жёстким максимумом; не отдавай всю таблицу одним ответом.
- Операции, создающие ресурсы, поддерживай идемпотентно: заголовок `Idempotency-Key` или уникальный ключ в БД. Повторный запрос не должен создавать дубль.
- Описание контракта веди в OpenAPI; генерацию типов и серверных заглушек можно делать через `oapi-codegen`, но проверяй, что сгенерированный код соответствует версии инструмента и не попадает вручную в правки.
- Аутентификацию, проверку прав, CORS и ограничение частоты выноси в middleware и применяй явно к нужным группам маршрутов. Авторизацию проверяй на каждом объекте, а не только факт входа.
- Для потоковых ответов (SSE) используй `http.Flusher`, проверяй `r.Context().Done()` и не ставь `WriteTimeout` меньше времени жизни потока. WebSocket подключай через проверенную библиотеку и проверяй `Origin` при апгрейде.

## Серверный веб-интерфейс

Шаблоны и статика через `//go:embed`:

```go
package web

import (
    "embed"
    "html/template"
    "io/fs"
    "net/http"
)

//go:embed templates/*.html static/*
var assets embed.FS

type pageData struct {
    Title string
}

func NewHandler() (http.Handler, error) {
    tmpl, err := template.ParseFS(assets, "templates/*.html")
    if err != nil {
        return nil, err
    }
    static, err := fs.Sub(assets, "static")
    if err != nil {
        return nil, err
    }

    mux := http.NewServeMux()
    mux.Handle("GET /static/", http.StripPrefix("/static/", http.FileServer(http.FS(static))))
    mux.HandleFunc("GET /", func(w http.ResponseWriter, r *http.Request) {
        if r.URL.Path != "/" {
            http.NotFound(w, r)
            return
        }
        w.Header().Set("Content-Type", "text/html; charset=utf-8")
        if err := tmpl.ExecuteTemplate(w, "index.html", pageData{Title: "Главная"}); err != nil {
            http.Error(w, "template error", http.StatusInternalServerError)
        }
    })
    return mux, nil
}
```

Шаблон `web/templates/index.html`:

```html
{{define "index.html"}}<!doctype html>
<html lang="ru">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>{{.Title}}</title>
    <link rel="stylesheet" href="/static/app.css">
</head>
<body>
    <main>
        <h1>{{.Title}}</h1>
    </main>
</body>
</html>{{end}}
```

Правила интерфейса:

- Для HTML используй только `html/template`: он экранирует значения по контексту. `text/template` для HTML и `template.HTML` на пользовательских данных недопустимы.
- Загружай шаблоны один раз при старте, а не на каждый запрос. Для страниц с разными layout используй `{{define}}`/`{{template}}` или `ParseFS` с набором файлов.
- Не передавай в шаблон секреты, токены и лишние поля модели: в шаблон попадает только то, что нужно странице.
- Формы отправляй методом `POST` и после успешной обработки делай редирект на `GET` (Post/Redirect/Get), чтобы обновление страницы не повторяло действие.
- Для форм с куками добавляй защиту от CSRF: токен в сессии и скрытое поле, проверка на сервере, либо middleware с проверкой `Origin`/`Sec-Fetch-Site`. Куки сессии — `HttpOnly`, `Secure`, `SameSite=Lax` или `Strict`.
- Не храни токены аутентификации в `localStorage`; сессию держи в `HttpOnly`-куке с серверным хранилищем или подписанной кукой без секретов.
- Статику отдавай с `Cache-Control` и версионированием имён файлов; для SPA отдавай `index.html` на неизвестные пути, кроме `/api/` и `/static/`.
- Если фронтенд на React/Vue, он собирается отдельно, а Go отдаёт статику и API. Не смешивай серверные шаблоны и SPA в одном разделе без причины.
- Соблюдай доступность: семантические элементы, подписи к полям, видимый фокус, контраст, `lang` у `<html>`.

## Безопасность

Подробный процесс — в [руководстве по безопасности](security.md) и [руководстве по HTTP](http.md). Минимальный набор для веб-приложения:

- Заголовки безопасности: `Content-Security-Policy` без `unsafe-inline` по умолчанию, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `X-Frame-Options: DENY` или `frame-ancestors`, `Strict-Transport-Security` за TLS.
- CORS — явный белый список источников; `*` вместе с учётными данными запрещён.
- Ограничение частоты на входе и чувствительных эндпоинтах, например через `golang.org/x/time/rate` по IP или ключу.
- Таймауты сервера и клиента, лимиты тела и размера ответа, ограничение параллельности.
- Параметризованные SQL-запросы, проверка прав на каждом объекте, защита от SSRF при запросах по пользовательским адресам.
- Загрузки файлов: лимит размера, проверка содержимого по сигнатурам, случайное имя, хранение вне корня веб-сервера, отдача через обработчик с проверкой прав и `Content-Disposition: attachment`.
- `pprof`, `/debug` и административные эндпоинты не выставляй в публичную сеть; для них отдельный порт или аутентификация.
- Логи без паролей, токенов, кук и тел запросов с секретами; ошибки клиенту без внутренних деталей.
- TLS завершай на сервере или обратном прокси; для внутренних сертификатов добавляй корневой сертификат в `RootCAs`, а не отключай проверку.

## Тестирование

```go
package httpapi

import (
    "io"
    "log/slog"
    "net/http"
    "net/http/httptest"
    "strings"
    "testing"
)

func TestCreateItemRejectsEmptyName(t *testing.T) {
    logger := slog.New(slog.NewTextHandler(io.Discard, nil))
    router, err := NewRouter(logger)
    if err != nil {
        t.Fatalf("не удалось создать роутер: %v", err)
    }
    req := httptest.NewRequest(http.MethodPost, "/api/v1/items", strings.NewReader(`{"name":" "}`))
    rec := httptest.NewRecorder()

    router.ServeHTTP(rec, req)

    if rec.Code != http.StatusUnprocessableEntity {
        t.Fatalf("ожидался код 422, получен %d: %s", rec.Code, rec.Body.String())
    }
}
```

- Обработчики проверяй через `httptest.NewRequest` и `httptest.NewRecorder`; сквозные сценарии — через `httptest.NewServer` с настроенным `http.Client`.
- Проверяй коды, `Content-Type`, JSON, заголовки безопасности, лимиты тела и ошибки валидации.
- Шаблоны тестируй через `template.ParseFS` и `ExecuteTemplate` в буфер; проверяй экранирование пользовательских данных.
- Запускай `go test -race ./...`; для тестов с БД используй отдельную схему или контейнер и не ходи в продакшен.

## Сборка и запуск

```sh
go build -trimpath -ldflags "-s -w" -o bin/web ./cmd/web
```

- `CGO_ENABLED=0` даёт статический бинарник, если не нужны cgo-зависимости; для `-race` нужен `CGO_ENABLED=1` и компилятор C.
- Встраивай шаблоны и статику в бинарник через `//go:embed`; каталог `bin/` добавь в `.gitignore`.
- В контейнере используй многоступенчатую сборку, минимальный базовый образ и непривилегированного пользователя; порт и `ADDR` задавай явно.
- Миграции применяй отдельной командой или при старте с блокировкой, но не в каждом экземпляре одновременно.
- Для продакшена ставь перед приложением обратный прокси или балансировщик для TLS и статики, если так принято в проекте.

## Чек-лист

- [ ] Тип приложения и стек выбраны по задаче; лишних зависимостей нет.
- [ ] `main` тонкий, конфигурация проверяется при старте, секреты не в коде и не в логах.
- [ ] У сервера заданы таймауты, есть восстановление после паники, логирование и плавное завершение.
- [ ] API версионировано, тела ограничены, ошибки единообразны и не раскрывают внутренние детали.
- [ ] HTML строится через `html/template`, статика и шаблоны встроены, формы защищены от CSRF.
- [ ] Настроены заголовки безопасности, CORS, ограничение частоты и проверка прав.
- [ ] Есть тесты обработчиков, шаблонов и сквозных сценариев; `go vet ./...` и `go test -race ./...` проходят.
