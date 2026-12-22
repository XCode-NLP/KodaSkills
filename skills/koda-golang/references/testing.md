# Тестирование на Go

Руководство по табличным тестам, подтестам, fuzz, бенчмаркам, `testing/synctest` и проверке гонок. Документация — в [testing](https://pkg.go.dev/testing) и [go help test](https://pkg.go.dev/cmd/go#hdr-Test_packages).

## Базовые команды

```sh
go test ./...
go test -race -count=1 -shuffle=on ./...
go test -run 'TestParse/число' -v ./internal/parser
go test -short ./...
go test -coverprofile=cover.out ./... && go tool cover -html=cover.out
```

- `-count=1` отключает кэш результатов тестов, `-shuffle=on` перемешивает порядок, `-race` включает детектор гонок (нужен cgo и компилятор C).
- `-run` и `-bench` принимают регулярные выражения по частям имени через `/`; `-skip` исключает совпадения.
- `go test` выполняет часть анализаторов `go vet`; полный `go vet ./...` запускай отдельно.

## Табличные тесты и подтесты

```go
func TestParse(t *testing.T) {
    tests := []struct {
        name    string
        in      string
        want    int
        wantErr error
    }{
        {name: "число", in: "42", want: 42},
        {name: "пусто", in: "", wantErr: ErrEmpty},
    }

    for _, tc := range tests {
        t.Run(tc.name, func(t *testing.T) {
            t.Parallel()

            got, err := Parse(tc.in)
            if !errors.Is(err, tc.wantErr) {
                t.Fatalf("Parse(%q) err = %v, want %v", tc.in, err, tc.wantErr)
            }
            if got != tc.want {
                t.Errorf("Parse(%q) = %d, want %d", tc.in, got, tc.want)
            }
        })
    }
}
```

- Называй тесты по поведению, сообщения об ошибках — с фактическим и ожидаемым значением.
- `t.Helper()` в вспомогательных функциях, чтобы номер строки указывал на вызов; `t.Cleanup(f)` освобождает ресурсы; `t.TempDir()` даёт временный каталог; `t.Setenv(k, v)` изолирует переменные окружения.
- `t.Setenv` нельзя вызывать в параллельном тесте или его подтесте. `t.Context()` (Go 1.24+) возвращает контекст, отменяемый после теста.
- С Go 1.22 переменные цикла не требуют копирования; в проектах с `go 1.21` и ниже копируй `tc := tc`.
- Для сравнения структур и диффов используй `go-cmp` (`cmp.Diff`), если он принят в проекте; иначе пиши явные проверки. Не подключай тяжёлую библиотеку проверок только ради нового теста.
- Мок-фреймворки применяй, только если они уже используются в проекте; предпочитай простые фейки на интерфейсах.
- `TestMain(m *testing.M)` нужен редко: для общей настройки и `os.Exit(m.Run())`.

## HTTP и внешние зависимости

- Обработчики проверяй через `httptest.NewRecorder` и `httptest.NewRequest`, сквозные сценарии — через `httptest.NewServer` и настоящий `http.Client`.
- Подменяй сеть через `net.Pipe`, `httptest`, фейковые реализации интерфейсов; не ходи в реальную сеть из модульных тестов.
- Интеграционные тесты с БД или внешними сервисами прячь за тег сборки `//go:build integration` и запускай отдельно: `go test -tags=integration ./...`.

## Fuzz-тестирование

```go
func FuzzParse(f *testing.F) {
    f.Add("42")
    f.Fuzz(func(t *testing.T, in string) {
        got, err := Parse(in)
        if err == nil {
            want, convErr := strconv.Atoi(in)
            if convErr != nil {
                t.Fatalf("Parse(%q) = %d, а strconv.Atoi вернул %v", in, got, convErr)
            }
            if got != want {
                t.Fatalf("Parse(%q) = %d, want %d", in, got, want)
            }
        }
    })
}
```

- Запуск: `go test -fuzz=FuzzParse -fuzztime=30s ./internal/parser`.
- Начальный корпус задаётся `f.Add(...)` и файлами в `testdata/fuzz/<Имя>/`; типы аргументов `F.Fuzz` — `string`, `[]byte`, целые, `float32/64`, `bool`.
- При падении вход сохраняется в `testdata/fuzz/<Имя>/` и становится регрессионным. Некорректный вход можно пропустить через `t.Skip`.
- Фаззинг ищи на парсерах, декодерах, валидаторах и обработчиках ввода.

## Бенчмарки

```go
func BenchmarkParse(b *testing.B) {
    b.ReportAllocs()
    for b.Loop() {
        _, _ = Parse("42")
    }
}
```

- Используй `for b.Loop()` (Go 1.24+): подготовка до цикла выполняется один раз, результаты не выбрасываются компилятором.
- Запуск: `go test -bench=. -benchmem -run=^$ -count=10 ./internal/parser > new.txt`; сравнение двух прогонов — `benchstat old.txt new.txt` из `golang.org/x/perf/cmd/benchstat`.
- `b.SetBytes(n)` для пропускной способности, `b.RunParallel` для параллельной нагрузки, `b.Run` для подбенчмарков.
- Не делай выводов по одному прогону: учитывай разброс, шум и `-count`.

## testing/synctest

С Go 1.25 пакет `testing/synctest` стабилен и позволяет детерминированно тестировать конкурентный код и таймеры:

```go
func TestTimeout(t *testing.T) {
    synctest.Test(t, func(t *testing.T) {
        ctx, cancel := context.WithTimeout(t.Context(), time.Second)
        defer cancel()

        time.Sleep(500 * time.Millisecond)
        synctest.Wait()
        if err := ctx.Err(); err != nil {
            t.Fatalf("до таймаута: %v", err)
        }

        synctest.Sleep(500 * time.Millisecond)
        if !errors.Is(ctx.Err(), context.DeadlineExceeded) {
            t.Fatalf("после таймаута: %v", ctx.Err())
        }
    })
}
```

- `synctest.Test(t, f)` запускает тест в изолированном «пузыре» с виртуальными часами; `synctest.Wait()` ждёт, пока все горутины пузыря не заблокируются; `synctest.Sleep(d)` переводит часы и ждёт стабилизации.
- Начальное время пузыря — полночь UTC 2000-01-01. Время движется, только когда все горутины пузыря надёжно заблокированы (каналы пузыря, `select` по ним, `sync.Cond.Wait`, `sync.WaitGroup.Wait`, `time.Sleep`).
- Внутри пузыря не используй сеть, внешние процессы, `t.Run`, `t.Parallel` и `t.Deadline`. `Test` ждёт завершения всех горутин и падает при взаимной блокировке.
- `WaitGroup` в переменной уровня пакета (`var wg sync.WaitGroup`) не привязывается к пузырю; используй указатель (`wg := new(sync.WaitGroup)`).
- Если проект нацелен на Go 1.24, пакет доступен только с `GOEXPERIMENT=synctest` и старым API.

## Покрытие и качество тестов

- Покрытие — ориентир, а не цель: проверяй `go tool cover -func=cover.out` и граничные ветви, а не гоняйся за процентами.
- Проверяй ошибки и граничные случаи: пустой ввод, отменённый контекст, таймауты, дубли, параллельный доступ.
- Борись с нестабильными тестами: избегай `time.Sleep` в ожидании событий (используй каналы, `sync.WaitGroup`, `synctest`), фиксируй зерно генератора, прогоняй `go test -count=100` для подозрительных тестов.

## Чек-лист

- [ ] Табличные тесты покрывают успешные и ошибочные сценарии, есть подтесты и понятные сообщения.
- [ ] `go test ./...` и `go test -race ./...` проходят, в CI отключён кэш (`-count=1`).
- [ ] Для критичного разбора ввода есть fuzz-тест, регрессионные входы сохранены.
- [ ] Для таймеров и горутин применяется `testing/synctest` вместо `time.Sleep`.
- [ ] Бенчмарки оформлены через `b.Loop()` и сравниваются через `benchstat`.
