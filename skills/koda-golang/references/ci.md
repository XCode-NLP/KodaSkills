# Непрерывная интеграция Go-проекта

Руководство по этапам CI, кэшированию, линтерам, проверке уязвимостей и сборке образов. Актуальные версии действий и образов сверяй с их документацией и [политикой поддержки Go](https://go.dev/doc/devel/release).

## Шаг 1. Закрепи версию Go

- Версия Go в CI должна совпадать с `go.mod` и `toolchain`, а в идеале — с версией в образе продакшена.
- Задавай `GOTOOLCHAIN=local`, чтобы сборка падала при несовпадении версии и не скачивала набор инструментов молча.
- Выводи `go version` и `go env` в начале шага для диагностики.

```sh
go version
go env GOVERSION GOOS GOARCH GOMODCACHE GOCACHE GOTOOLCHAIN
```

## Шаг 2. Порядок проверок

```sh
test -z "$(gofmt -l .)"
go vet ./...
go test -race -count=1 -shuffle=on -coverprofile=cover.out ./...
go tool cover -func=cover.out | tail -1
golangci-lint run ./...
staticcheck ./...
govulncheck ./...
```

| Этап | Команда | Назначение |
|---|---|---|
| формат | `gofmt -l .` | пустой вывод — код отформатирован |
| встроенные проверки | `go vet ./...` | анализаторы компилятора и стандартные проверки |
| тесты | `go test -race -count=1 ./...` | гонки, отключение кэша, покрытие |
| линтер | `golangci-lint run ./...` | набор линтеров по конфигурации проекта |
| статический анализ | `staticcheck ./...` | углублённые проверки SA/S/ST/QF |
| уязвимости | `govulncheck ./...` | достижимые уязвимости Go и модулей |
| сборка | `go build ./...` | проверка всех пакетов и тегов сборки |

- Не запускай автоисправления в CI (`golangci-lint run --fix`, `gofmt -w`): проверка должна только сообщать о проблемах.
- Тесты с `-short` допустимы для быстрого этапа, полный набор запускай отдельно.
- Для сборки матрицы `GOOS`/`GOARCH` используй `go tool dist list` и собирай только реально поддерживаемые цели.

## Шаг 3. Настройка golangci-lint

Актуальная версия использует конфигурацию формата версии 2 (`.golangci.yml`). Пример:

```yaml
version: "2"

run:
  timeout: 5m
  modules-download-mode: readonly

linters:
  default: standard
  enable:
    - bodyclose
    - errorlint
    - gosec
    - misspell
    - noctx
    - rowserrcheck
    - sqlclosecheck
  exclusions:
    rules:
      - path: _test\.go
        linters:
          - gosec
```

- `default: standard` включает базовый набор; дополнительные линтеры подключай по одному и исправляй находки, а не глуши `//nolint` без причины.
- Не дублируй `govet` и `staticcheck` отдельными шагами, если они уже включены в `golangci-lint`; выбери один способ.
- Старый код можно проверять только по диффу (`issues.new-from-rev`), но новые изменения должны быть чистыми.

## Шаг 4. Кэширование

- Кэшируй `GOMODCACHE` (обычно `go env GOMODCACHE`) и `GOCACHE` (каталог сборки) с ключом по `go.sum` и версии Go.
- Не кэшируй `vendor/` и результаты тестов между разными версиями Go.
- В CI задавай `-mod=readonly`, чтобы сборка не правила `go.mod` и `go.sum`.

## Шаг 5. GitHub Actions

```yaml
name: ci

on:
  push:
    branches: [main]
  pull_request:

jobs:
  test:
    runs-on: ubuntu-latest
    env:
      GOTOOLCHAIN: local
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-go@v5
        with:
          go-version-file: go.mod
          cache: true
      - run: go version
      - run: test -z "$(gofmt -l .)"
      - run: go vet ./...
      - run: go test -race -count=1 -shuffle=on -coverprofile=cover.out ./...
      - run: go build ./...
```

- Версии действий (`actions/checkout`, `actions/setup-go`) сверяй с их актуальными релизами.
- Для линтеров и `govulncheck` используй закреплённые версии (директива `tool` в `go.mod` или зафиксированный релиз инструмента), а не `@latest`.
- Покрытие загружай в систему отчётности только при наличии политики проекта.

## Шаг 6. GitLab CI

```yaml
test:
  image: golang:1.27
  variables:
    GOTOOLCHAIN: local
    GOFLAGS: -mod=readonly
    GOMODCACHE: $CI_PROJECT_DIR/.go/pkg/mod
    GOCACHE: $CI_PROJECT_DIR/.go/build-cache
  cache:
    key:
      files:
        - go.sum
    paths:
      - .go/pkg/mod/
      - .go/build-cache/
  script:
    - go version
    - test -z "$(gofmt -l .)"
    - go vet ./...
    - go test -race -count=1 -shuffle=on ./...
```

- Тег образа `golang` должен соответствовать `go.mod`; проверяй поддерживаемые версии перед обновлением.
- Для детектора гонок в образе нужны компилятор C и cgo; в минимальных образах добавь пакеты сборки.

## Шаг 7. Сборка и упаковка

```sh
GOOS=linux GOARCH=amd64 CGO_ENABLED=0 \
  go build -trimpath -ldflags="-s -w -X main.version=${VERSION}" \
  -o dist/app-linux-amd64 ./cmd/app
```

```dockerfile
# Пример: сверь актуальную поддерживаемую версию Go на go.dev/doc/devel/release
FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY . .
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/app ./cmd/app

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /out/app /app
USER nonroot:nonroot
ENTRYPOINT ["/app"]
```

- Многоэтапная сборка с кэшем модулей и сборки ускоряет пайплайн; финальный образ — минимальный, без компилятора и оболочки.
- Запускай контейнер от непривилегированного пользователя; если нужны сертификаты или часовые пояса, добавь их явно.
- `CGO_ENABLED=0` даёт статический бинарник; если cgo необходим (например, системный драйвер или `-race` в тестах), фиксируй нужные библиотеки в образе.

## Шаг 8. Единая локальная команда

Добавь в `Makefile` цели, повторяющие CI, чтобы разработчик запускал то же самое локально:

```make
.PHONY: fmt vet test lint vuln ci

fmt:
	gofmt -l .

vet:
	go vet ./...

test:
	go test -race -count=1 ./...

lint:
	golangci-lint run ./...

vuln:
	govulncheck ./...

ci: fmt vet test lint vuln
```

## Чек-лист

- [ ] Версия Go в CI, `go.mod` и образе согласована, задан `GOTOOLCHAIN=local`.
- [ ] Формат, `go vet`, тесты с `-race`, линтер, `govulncheck` и сборка выполняются в одном пайплайне.
- [ ] Кэш `GOMODCACHE` и `GOCACHE` настроен, `-mod=readonly` включён.
- [ ] Версии инструментов и образов закреплены, автоисправления в CI не применяются.
- [ ] Локальные цели `Makefile` совпадают с командами CI.
