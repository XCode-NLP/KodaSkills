# Идиомы Go

Руководство по ошибкам, `context`, интерфейсам, дженерикам, итераторам, конкурентности и типовым ловушкам. Языковую спецификацию смотри в [Go Spec](https://go.dev/ref/spec), эффективные приёмы — в [Effective Go](https://go.dev/doc/effective_go).

## Ошибки

```go
var ErrNotFound = errors.New("not found")

type ValidationError struct {
    Field string
    Err   error
}

func (e *ValidationError) Error() string { return "invalid " + e.Field + ": " + e.Err.Error() }
func (e *ValidationError) Unwrap() error { return e.Err }

func loadUser(ctx context.Context, repo UserRepo, id string) (*User, error) {
    u, err := repo.Find(ctx, id)
    if err != nil {
        if errors.Is(err, sql.ErrNoRows) {
            return nil, fmt.Errorf("load user %q: %w", id, ErrNotFound)
        }
        return nil, fmt.Errorf("load user %q: %w", id, err)
    }
    return u, nil
}
```

- Ошибка — последний результат функции; обрабатывай её сразу, не откладывай проверку.
- Оборачивай через `fmt.Errorf("...: %w", err)` и добавляй контекст действия. Несколько ошибок объединяй через `errors.Join`.
- Проверяй через `errors.Is` и `errors.As`, не сравнивай строки ошибок и не используй `==` для обёрнутых ошибок.
- Ожидаемые условия оформляй сентинельными ошибками (`ErrNotFound`), структурированные данные — собственным типом с методами `Error()` и `Unwrap()`.
- `panic` допустим только для нарушений инвариантов программистом, не для ошибок ввода. В библиотеках не паникуй; `recover` применяй только на границах (HTTP-middleware, запуск горутин), чтобы не ронять процесс.
- Не логируй ошибку и одновременно не возвращай её вызывающему: выбери один уровень.
- С Go 1.27 `go vet` предупреждает о `fmt.Errorf("%w", p)`, где `p` — указатель на тип, реализующий `error`; оборачивай значение или интерфейс `error`.

## Context

```go
func (s *Service) Sync(ctx context.Context, id string) error {
    ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
    defer cancel()

    if err := s.repo.MarkRunning(ctx, id); err != nil {
        return fmt.Errorf("mark running: %w", err)
    }
    return nil
}
```

- `ctx context.Context` — первый параметр функции, работающей с I/O или конкурентностью. Не храни контекст в структурах.
- Не передавай `nil` вместо контекста: на входе программы используй `context.Background()` или `t.Context()` в тестах.
- Всегда вызывай `defer cancel()` после `WithCancel`, `WithTimeout`, `WithDeadline`.
- `context.WithValue` — только для метаданных запроса (идентификатор запроса, аутентификация) с собственным ключом-типом; параметры передавай аргументами.
- Используй `context.AfterFunc` для реакции на отмену, `context.WithoutCancel` для фоновой работы, которую не должна обрывать отмена запроса, `context.WithCancelCause` для причины отмены.
- Проверяй `ctx.Err()` в длинных циклах и передавай контекст во все блокирующие вызовы, включая запросы к БД и HTTP-клиент.
- Отменённый контекст не должен приводить к утечке ресурсов: закрывай строки, тела ответов, файлы в `defer`.

## Интерфейсы

- Объявляй интерфейс там, где он используется, а не рядом с реализацией. Принимай интерфейсы, возвращай конкретные типы.
- Делай интерфейсы маленькими: 1–3 метода (`io.Reader`, `io.Writer`, `fmt.Stringer`, `error`).
- Не абстрагируй заранее: сначала конкретный тип, интерфейс — когда появился второй потребитель или тестовая подмена.
- Проверяй соответствие интерфейсу во время компиляции: `var _ io.Writer = (*Buffer)(nil)`.
- Не используй `any`/`interface{}` там, где подходит дженерик или конкретный тип.

## Дженерики

```go
func Map[T, U any](s []T, f func(T) U) []U {
    out := make([]U, 0, len(s))
    for _, v := range s {
        out = append(out, f(v))
    }
    return out
}
```

- Ограничения: `any`, `comparable`, `~int | ~int64`, интерфейсы с методами. Для стандартных операций используй пакеты `slices`, `maps`, `cmp`.
- Дженерики подходят для контейнеров, алгоритмов и типобезопасных преобразований; поведение описывай интерфейсами.
- Выводи типы аргументов, не дублируй параметры явно без необходимости.
- Учитывай новые возможности: generic type aliases (Go 1.24), самоссылающиеся ограничения (Go 1.26), generic methods (Go 1.27). Не используй их, если проект нацелен на более старую версию.

## Итераторы и диапазоны

```go
func (t *Tree) All() iter.Seq[int] {
    return func(yield func(int) bool) {
        for _, v := range t.values {
            if !yield(v) {
                return
            }
        }
    }
}

for v := range tree.All() {
    fmt.Println(v)
}
```

- С Go 1.23 `range` работает с функциями-итераторами: `iter.Seq[V]` и `iter.Seq2[K, V]`.
- Готовые итераторы: `slices.Values`, `slices.All`, `slices.Backward`, `maps.Keys`, `maps.Values`, `maps.All`, `bytes.Lines`, `strings.SplitSeq`. Собирай результат через `slices.Collect`, сортируй через `slices.Sorted`.
- Итератор обязан возвращать `false` из `yield` и завершаться; проверяй это в тестах.
- С Go 1.22 переменная цикла создаётся на каждую итерацию, поэтому замыкания в `go func()` корректно захватывают значения. `range` по целому числу: `for i := range 10`.
- Встроенные функции `min`, `max`, `clear` доступны с Go 1.21.

## Конкурентность

```go
func fetchAll(ctx context.Context, urls []string) ([]string, error) {
    g, ctx := errgroup.WithContext(ctx)
    g.SetLimit(8)
    results := make([]string, len(urls))
    for i, u := range urls {
        g.Go(func() error {
            body, err := fetch(ctx, u)
            if err != nil {
                return fmt.Errorf("fetch %s: %w", u, err)
            }
            results[i] = body
            return nil
        })
    }
    if err := g.Wait(); err != nil {
        return nil, err
    }
    return results, nil
}
```

- Запускай горутины только с понятным владельцем и способом завершения: контекст, закрытие канала, `errgroup.Wait`.
- Канал закрывает отправитель и только один раз. Приём через `for v := range ch`. Небуферизованный канал — для синхронизации, буферизованный — только с обоснованным размером.
- В `select` всегда добавляй ветку `context.Done()` там, где операция может быть отменена. `nil`-канал навсегда блокируется и годится для отключения ветки.
- `time.After` в цикле создаёт таймер на каждую итерацию; используй `time.NewTimer` с `Reset`/`Stop`.
- Синхронизация: `sync.Mutex`/`RWMutex` с короткой критической секцией, `sync.Once`/`OnceFunc`/`OnceValue`, `sync.WaitGroup` (с Go 1.25 доступен `wg.Go(f)`), типизированный `sync/atomic` (`atomic.Int64`, `atomic.Pointer[T]`, `atomic.Bool`).
- `sync.Map` применяй только для специфичных шаблонов доступа; в остальных случаях карта под мьютексом.
- Для ограничения параллельности используй `errgroup.SetLimit`, пул обработчиков или семафор; не запускай неограниченное число горутин на запрос.
- Обнаруживай гонки через `go test -race` и прогон сценариев в CI; помни, что детектор видит только выполненные пути.
- С Go 1.27 доступен профиль утечек горутин `goroutineleak`; в тестах применяй `testing/synctest` и `goleak` по необходимости.

## Типовые ловушки

- Срезы разделяют базовый массив: `append` может перезаписать чужие данные, а подрезанный срез удерживает весь массив. Копируй через `slices.Clone` или `copy`.
- Порядок обхода карты случаен; конкурентная запись в карту — фатальная ошибка. Читать без записи безопасно.
- Запись в `nil`-карту паникует, `append` в `nil`-срез работает.
- `defer` внутри цикла накапливается до выхода из функции — выноси тело цикла в функцию или закрывай явно.
- `errors.As` требует указатель на тип, реализующий `error`.
- Не копируй значения с мьютексом после первого использования (`go vet` проверяет `copylocks`).
- Закрывай `resp.Body` и вычитывай его (`io.Copy(io.Discard, resp.Body)`) для переиспользования соединений; ограничивай размер чтения `io.LimitReader`.
- `time.Duration` — целое число наносекунд; не передавай голые числа, используй `time.Second`, `time.Millisecond`.
