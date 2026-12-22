# HTTP-сервисы и клиенты на Go

Руководство по `net/http`: маршрутизация, middleware, таймауты, плавное завершение, клиент и безопасность. Документация — в [net/http](https://pkg.go.dev/net/http) и [Go 1.22 ServeMux](https://go.dev/blog/routing-enhancements).

## Сервер и маршрутизация

```go
mux := http.NewServeMux()
mux.HandleFunc("GET /users/{id}", getUser)
mux.HandleFunc("POST /users", createUser)
mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
    w.WriteHeader(http.StatusOK)
})

srv := &http.Server{
    Addr:              ":8080",
    Handler:           chain(mux, withRequestID, withRecovery, withLogging),
    ReadHeaderTimeout: 5 * time.Second,
    ReadTimeout:       15 * time.Second,
    WriteTimeout:      30 * time.Second,
    IdleTimeout:       60 * time.Second,
    MaxHeaderBytes:    1 << 20,
    ErrorLog:          slog.NewLogLogger(logger.Handler(), slog.LevelError),
}
```

- С Go 1.22 `http.ServeMux` понимает методы и шаблоны: `"GET /users/{id}"`, `"GET /files/{path...}"`, `{$}` для точного совпадения конца пути. Параметр читается через `r.PathValue("id")`.
- При конфликте шаблонов `ServeMux` паникует при регистрации; более специфичный шаблон имеет приоритет. Несовпадение метода даёт `405` с заголовком `Allow`.
- Фреймворки (`chi`, `gin`, `echo`, `fiber`) допустимы, если уже используются в проекте; не смешивай несколько маршрутизаторов.
- Обработчик не должен делать работу, которая может длиться дольше `WriteTimeout`; для потоковых ответов задавай таймауты осознанно.

## Middleware

```go
type Middleware func(http.Handler) http.Handler

func chain(h http.Handler, mws ...Middleware) http.Handler {
    for i := len(mws) - 1; i >= 0; i-- {
        h = mws[i](h)
    }
    return h
}

func withRecovery(next http.Handler) http.Handler {
    return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
        defer func() {
            if v := recover(); v != nil {
                slog.Error("panic in handler", "value", v, "path", r.URL.Path)
                http.Error(w, "internal server error", http.StatusInternalServerError)
            }
        }()
        next.ServeHTTP(w, r)
    })
}
```

- Восстановление после паники — обязательная внешняя middleware; внутренние ошибки не отдавай клиенту.
- Логирование запросов с идентификатором запроса, методом, путём, статусом и длительностью; не логируй заголовки авторизации и тела запросов с секретами.
- Аутентификация, проверка прав, CORS, ограничение частоты и сжатие — отдельные middleware; порядок должен быть явным.
- Данные запроса в контекст клади через собственный тип ключа, а не строку.

## Разбор запроса и ответ

```go
func createUser(w http.ResponseWriter, r *http.Request) {
    r.Body = http.MaxBytesReader(w, r.Body, 1<<20)

    var req struct {
        Name string `json:"name"`
    }
    dec := json.NewDecoder(r.Body)
    dec.DisallowUnknownFields()
    if err := dec.Decode(&req); err != nil {
        http.Error(w, "invalid request body", http.StatusBadRequest)
        return
    }
    if strings.TrimSpace(req.Name) == "" {
        http.Error(w, "name is required", http.StatusUnprocessableEntity)
        return
    }

    w.Header().Set("Content-Type", "application/json")
    w.WriteHeader(http.StatusCreated)
    _ = json.NewEncoder(w).Encode(map[string]string{"name": req.Name})
}
```

- Ограничивай размер тела через `http.MaxBytesReader`, проверяй поля и возвращай осмысленные коды (`400`, `404`, `409`, `422`).
- Не отдавай текст внутренних ошибок и трассировки клиенту; логируй их на сервере.
- Для HTML используй `html/template` (автоэкранирование), `text/template` — только для не-HTML текста.
- Шаблоны и статику встраивай через `//go:embed` и загружай один раз при старте.
- Для потоковых ответов (SSE) проверяй `r.Context().Done()`, используй `http.Flusher` и задавай заголовки `Content-Type: text/event-stream`, `Cache-Control: no-cache`.

## Плавное завершение

```go
ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
defer stop()

errCh := make(chan error, 1)
go func() { errCh <- srv.ListenAndServe() }()

select {
case err := <-errCh:
    if err != nil && !errors.Is(err, http.ErrServerClosed) {
        return fmt.Errorf("listen: %w", err)
    }
case <-ctx.Done():
    shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
    defer cancel()
    if err := srv.Shutdown(shutdownCtx); err != nil {
        return fmt.Errorf("shutdown: %w", err)
    }
}
```

- `srv.Shutdown` перестаёт принимать новые соединения и ждёт завершения активных запросов; по истечении таймаута вызывай `srv.Close`.
- Останавливай фоновые задачи и воркеры по тому же сигналу, дожидаясь их завершения.

## HTTP-клиент

```go
client := &http.Client{
    Timeout: 10 * time.Second,
    Transport: &http.Transport{
        MaxIdleConns:          100,
        MaxIdleConnsPerHost:   10,
        IdleConnTimeout:       90 * time.Second,
        TLSHandshakeTimeout:   5 * time.Second,
        ResponseHeaderTimeout: 5 * time.Second,
        ExpectContinueTimeout: 1 * time.Second,
    },
}

req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
if err != nil {
    return nil, fmt.Errorf("new request: %w", err)
}
resp, err := client.Do(req)
if err != nil {
    return nil, fmt.Errorf("do request: %w", err)
}
defer func() {
    _, _ = io.Copy(io.Discard, resp.Body)
    resp.Body.Close()
}()
```

- Переиспользуй один `http.Client` и `http.Transport` на всё приложение; не создавай клиент на каждый запрос.
- Всегда задавай таймаут (в клиенте или через контекст запроса); `http.DefaultClient` не имеет таймаута и не подходит для продакшена.
- Закрывай и вычитывай тело ответа, ограничивай его размер через `io.LimitReader`; проверяй статус-код.
- `InsecureSkipVerify: true` запрещён в продакшене; для внутренних сертификатов добавляй корневой сертификат в `RootCAs`.

## HTTP/2 и HTTP/3

- HTTP/2 включается автоматически при работе через TLS; для нешифрованного h2c и явного управления протоколами используй `http.Protocols` (Go 1.24+).
- HTTP/3 требует стороннюю библиотеку (например, на базе `quic-go`); добавляй только при реальной необходимости и проверяй совместимость.

## Безопасность HTTP-сервиса

- Задавай `ReadHeaderTimeout`, `ReadTimeout`, `WriteTimeout`, `IdleTimeout`; без них сервер уязвим к медленным атакам.
- Настраивай TLS явно (`MinVersion: tls.VersionTLS12`, предпочтительно 1.3), используй HSTS и базовые заголовки безопасности.
- CORS — строгий белый список источников, а не `*` для запросов с учётными данными.
- Для аутентификации по кукам добавляй защиту от CSRF; куки — `HttpOnly`, `Secure`, `SameSite`.
- Ограничивай частоту запросов и размеры тел, не выставляй `pprof` и отладочные эндпоинты в публичную сеть.

## Тестирование

- Обработчики — через `httptest.NewRequest` и `httptest.NewRecorder`.
- Сквозные сценарии — через `httptest.NewServer` и настроенный `http.Client`.
- Проверяй коды ответов, заголовки, лимиты тела, отмену контекста и таймауты.

## Чек-лист

- [ ] У сервера заданы все таймауты, есть middleware восстановления и логирования.
- [ ] Тела запросов и ответов ограничены, ошибки не раскрывают внутренние детали.
- [ ] Плавное завершение обрабатывает сигналы и фоновые задачи.
- [ ] Клиент переиспользуется, таймауты заданы, тела ответов закрываются.
- [ ] TLS, CORS, CSRF, заголовки безопасности настроены для продакшена.
