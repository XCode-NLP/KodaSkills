# CLI-приложения на Go

Руководство по быстрому созданию консольных приложений: выбор библиотеки, структура команд и флагов, контекст и сигналы, коды выхода, тестирование и сборка. API библиотек сверяй с версией в `go.mod` и их документацией, а не с заученными примерами.

## Выбор подхода

| Задача | Инструмент |
|---|---|
| Утилита с одним-двумя флагами, без подкоманд | стандартный `flag` |
| Несколько команд, вложенные команды, автодополнение, справка и версия | `github.com/spf13/cobra` |
| Небольшое приложение с декларативными командами и флагами | `github.com/urfave/cli/v2` или `v3` |
| Много флагов и конфигурации, описанной структурой с тегами | `github.com/alecthomas/kong` |

Не подключай `cobra` или другую библиотеку ради одного флага: стандартный `flag` не требует зависимостей и проще в поддержке. Для сложных CLI `cobra` — распространённый выбор: она даёт подкоманды, `--help`, `completion` и генерацию документации.

Версии зависимостей фиксируй через `go get <модуль>@<версия>` и коммить `go.mod` и `go.sum`. В CI не используй `@latest` и `go run ...@latest`: версия должна быть воспроизводимой.

## Структура проекта

```
.
├── cmd/
│   └── app/
│       └── main.go          # тонкая точка входа
├── internal/
│   └── cli/
│       ├── root.go          # корневая команда
│       └── serve.go         # подкоманды
├── go.mod
└── go.sum
```

Держи `main` тонким: создание контекста, вызов корневой команды, вывод ошибки и код выхода. Команды и флаги — в `internal/cli`, бизнес-логика — в отдельных пакетах. Конструктор корневой команды `NewRootCmd(version string) *cobra.Command` облегчает тестирование: в каждом тесте создаётся отдельный экземпляр.

## Стандартный `flag`

```go
package main

import (
    "flag"
    "fmt"
    "os"
)

func main() {
    fs := flag.NewFlagSet("app", flag.ContinueOnError)
    addr := fs.String("addr", ":8080", "адрес прослушивания")
    fs.Usage = func() {
        fmt.Fprintf(fs.Output(), "Использование: app [флаги]\n")
        fs.PrintDefaults()
    }
    if err := fs.Parse(os.Args[1:]); err != nil {
        os.Exit(2)
    }
    fmt.Println("слушаю", *addr)
}
```

- `flag.ContinueOnError` позволяет обработать ошибку разбора и вернуть свой код выхода; `flag.ExitOnError` завершает процесс сам.
- `fs.Args()` содержит позиционные аргументы после флагов; проверяй их число явно.
- Для повторяемых флагов и значений через запятую реализуй `flag.Value` или используй `flag.Func`.
- Порядок `-flag value` и `-flag=value` одинаков; флаги после позиционных аргументов `flag` не разбирает — либо переставляй аргументы, либо используй библиотеку с поддержкой перемешанных флагов.

## `cobra`

Установка зависимости в существующий модуль:

```sh
go get github.com/spf13/cobra@<версия>
```

Точка входа `cmd/app/main.go`:

```go
package main

import (
    "context"
    "fmt"
    "os"
    "os/signal"
    "syscall"

    "example.com/app/internal/cli"
)

// version задаётся при сборке: -ldflags "-X main.version=1.2.3".
var version = "dev"

func main() {
    ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
    defer stop()

    cmd := cli.NewRootCmd(version)
    if err := cmd.ExecuteContext(ctx); err != nil {
        fmt.Fprintln(os.Stderr, "ошибка:", err)
        os.Exit(1)
    }
}
```

Корневая команда `internal/cli/root.go`:

```go
package cli

import "github.com/spf13/cobra"

func NewRootCmd(version string) *cobra.Command {
    cmd := &cobra.Command{
        Use:           "app",
        Short:         "Краткое описание приложения",
        Version:       version,
        SilenceUsage:  true,
        SilenceErrors: true,
    }
    cmd.SetVersionTemplate("{{.Version}}\n")
    cmd.AddCommand(newServeCmd())
    return cmd
}
```

Подкоманда `internal/cli/serve.go`:

```go
package cli

import (
    "fmt"
    "time"

    "github.com/spf13/cobra"
)

func newServeCmd() *cobra.Command {
    var addr string
    var timeout time.Duration

    cmd := &cobra.Command{
        Use:   "serve",
        Short: "Запустить сервер",
        Args:  cobra.NoArgs,
        RunE: func(cmd *cobra.Command, args []string) error {
            if timeout <= 0 {
                return fmt.Errorf("--timeout должен быть больше нуля")
            }
            fmt.Fprintf(cmd.OutOrStdout(), "слушаю %s (таймаут %s)\n", addr, timeout)
            // Здесь запуск сервера с cmd.Context() и ожидание отмены.
            return nil
        },
    }
    cmd.Flags().StringVarP(&addr, "addr", "a", ":8080", "адрес прослушивания")
    cmd.Flags().DurationVar(&timeout, "timeout", 5*time.Second, "таймаут")
    return cmd
}
```

Правила `cobra`:

- `PersistentFlags()` наследуются подкомандами (например, `--verbose`), `Flags()` действуют только на свою команду.
- Валидацию аргументов задавай через `Args`: `cobra.NoArgs`, `cobra.ExactArgs(1)`, `cobra.MinimumNArgs(1)`, `cobra.MatchAll(...)`. Не разбирай `args` вручную без проверки длины.
- Используй `RunE` и возвращай ошибку, а не вызывай `os.Exit` внутри команды: так работают тесты и единая обработка ошибок.
- `SilenceUsage: true` не печатает справку при ошибке выполнения; `SilenceErrors: true` передаёт вывод ошибки в `main`.
- Встроенная команда `completion` генерирует скрипты автодополнения: `app completion bash`, `zsh`, `fish`, `powershell`. Для собственной документации используй `doc.GenMarkdownTree` из `github.com/spf13/cobra/doc`.
- Версию задавай через `Version` и шаблон `SetVersionTemplate`, а не отдельным флагом с ручной печатью.
- Для длительных команд проверяй `cmd.Context().Done()` и завершай работу по отмене.
- Скрытые служебные команды помечай `Hidden: true`; устаревшие — `Deprecated`.

## `urfave/cli`

```go
package main

import (
    "context"
    "fmt"
    "os"

    "github.com/urfave/cli/v2"
)

func main() {
    app := &cli.App{
        Name:  "app",
        Usage: "Краткое описание приложения",
        Flags: []cli.Flag{
            &cli.StringFlag{Name: "addr", Value: ":8080", Usage: "адрес прослушивания"},
        },
        Action: func(c *cli.Context) error {
            fmt.Println("слушаю", c.String("addr"))
            return nil
        },
    }
    if err := app.RunContext(context.Background(), os.Args); err != nil {
        fmt.Fprintln(os.Stderr, "ошибка:", err)
        os.Exit(1)
    }
}
```

В `urfave/cli` v3 вместо `cli.App` используется `cli.Command`, а запуск выполняется через `cli.RunContext`. Сверь версию в `go.mod` и документацию: API между v2 и v3 отличается.

## `kong`

```go
package main

import (
    "fmt"

    "github.com/alecthomas/kong"
)

type CLI struct {
    Addr  string   `help:"адрес прослушивания" default:":8080"`
    Serve ServeCmd `cmd:"" help:"Запустить сервер"`
}

type ServeCmd struct{}

func main() {
    var cli CLI
    ctx := kong.Parse(&cli)
    switch ctx.Command() {
    case "serve":
        fmt.Println("слушаю", cli.Addr)
    }
}
```

`kong` строит команды и флаги из тегов структуры и поддерживает вложенные команды. Проверяй, что теги соответствуют версии библиотеки, и не смешивай `kong` с `flag` в одном приложении без причины.

## Правила CLI

- **Потоки:** данные — в `stdout`, ошибки и диагностика — в `stderr`. Это позволяет использовать вывод в конвейерах (`app list | jq`).
- **Коды выхода:** `0` — успех, `1` — ошибка выполнения, `2` — неверные аргументы или флаги. Не возвращай `0` при ошибке и не используй `panic` как обработку ошибок.
- **Справка:** `--help` и `--version` должны работать без сети, конфигурации и побочных эффектов. Описание флагов и команд пиши кратко и по делу.
- **Секреты:** не принимай пароли и токены через флаги — они видны в `ps`, истории оболочки и логах. Читай их из переменных окружения, `stdin` или файла с правами `0600`; не выводи в `--help` и не логируй.
- **Контекст и сигналы:** создавай `context.WithCancel` или `signal.NotifyContext` в `main` и передавай контекст в команды; по `SIGINT`/`SIGTERM` завершай работу корректно, закрывая ресурсы.
- **Таймауты:** задавай их для сетевых операций и внешних вызовов; не полагайся на бесконечное ожидание.
- **Файлы и пути:** не пиши временные файлы в предсказуемые имена в общих каталогах; используй `os.MkdirTemp`/`os.CreateTemp` и удаляй их.
- **Логи:** используй `log/slog` и направляй логи в `stderr`; уровень задавай флагом `--verbose`/`--debug`, а не глобально.
- **Повторный запуск:** операции, меняющие состояние, делай идемпотентными или требуй явного `--force`; не удаляй и не перезаписывай файлы без подтверждения.

## Версия и сборка

```go
// cmd/app/main.go
var version = "dev"
```

```sh
go build -trimpath \
    -ldflags "-s -w -X main.version=$(git describe --tags --always --dirty)" \
    -o bin/app ./cmd/app
```

- `-trimpath` и `-ldflags "-s -w"` уменьшают бинарник и убирают локальные пути.
- `-X main.version=...` внедряет версию; для даты и ревизии добавь отдельные переменные и выводи их в `--version`.
- Кросс-компиляция: `GOOS=linux GOARCH=amd64 go build ...`; для `-race` нужен `CGO_ENABLED=1` и компилятор C.
- Не коммить собранные бинарники; каталог `bin/` добавь в `.gitignore`.

## Тестирование

Тестируй разбор аргументов и коды выхода, не запуская реальные внешние сервисы:

```go
package cli

import (
    "bytes"
    "context"
    "strings"
    "testing"
)

func TestServeRejectsNonPositiveTimeout(t *testing.T) {
    var out, errOut bytes.Buffer
    cmd := NewRootCmd("test")
    cmd.SetOut(&out)
    cmd.SetErr(&errOut)
    cmd.SetArgs([]string{"serve", "--timeout", "0s"})

    err := cmd.ExecuteContext(context.Background())
    if err == nil || !strings.Contains(err.Error(), "timeout") {
        t.Fatalf("ожидалась ошибка про таймаут, получено: %v", err)
    }
}
```

- Для каждой команды проверяй успешный сценарий, неверные флаги и лишние аргументы.
- Вывод сравнивай через буферы `SetOut`/`SetErr`, а не через перехват `os.Stdout`.
- Для интеграционных проверок собери бинарник во временный каталог и запусти `exec.CommandContext` с таймаутом; проверяй код возврата и потоки.

## Чек-лист

- [ ] Библиотека выбрана по задаче; для простой утилиты нет лишней зависимости.
- [ ] Версии зависимостей зафиксированы в `go.mod`; сборка воспроизводима.
- [ ] `main` тонкий, команды возвращают ошибку через `RunE`/`Action`, код выхода корректен.
- [ ] `--help` и `--version` работают без побочных эффектов; версия внедряется через `-ldflags`.
- [ ] Секреты не передаются флагами и не попадают в логи и справку.
- [ ] Контекст и сигналы обработаны; ресурсы закрываются.
- [ ] Есть тесты на разбор флагов, ошибки и коды выхода; `go vet ./...` и `go test ./...` проходят.
