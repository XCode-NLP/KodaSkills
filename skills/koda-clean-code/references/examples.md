# Примеры «до/после»

Короткие разборы показывают, как применять правила навыка на практике. Язык примеров условный: переноси приёмы на свой стек и учитывай идиомы проекта.

## Пример 1. Именование, ранний выход и магические значения

До:

```text
function proc(o, t) {
  let r = 0;
  if (o != null) {
    if (o.s == 1) {
      for (const x of o.items) {
        if (x.p > 0) {
          r += x.p * x.q * 0.2;
        }
      }
    }
  }
  return r;
}
```

После:

```text
const TAX_RATE = 0.2;

function calculateTax(order: Order | null): number {
  if (order === null || order.status !== OrderStatus.Active) {
    return 0;
  }

  let tax = 0;
  for (const item of order.items) {
    if (item.priceMinor > 0) {
      tax += item.priceMinor * item.quantity * TAX_RATE;
    }
  }
  return tax;
}
```

Что изменилось:

- имя функции и параметров говорит о назначении, а не о типах;
- статус-«магия» заменён перечислением;
- ранний выход убрал вложенность;
- ставка налога вынесена в константу с именем;
- единицы измерения (`priceMinor`) видны из имени.

## Пример 2. Декомпозиция длинной функции и устранение дублирования

До:

```python
def process_order(order):
    if order["status"] != "new":
        print("skip")
        return
    total = 0
    for item in order["items"]:
        total += item["price"] * item["count"]
    if order.get("discount"):
        total = total * 0.9
    if total > 10000:
        total = total * 0.95
    print(f"Order {order['id']}: {total}")
    db.save(order["id"], total, "processed")
    send_email(order["email"], f"Order {order['id']} total: {total}")
```

После:

```python
def process_order(order: dict) -> None:
    if order["status"] != "new":
        return

    total = calculate_order_total(order)
    save_processed_order(order["id"], total)
    send_order_notification(order["email"], order["id"], total)


def calculate_order_total(order: dict) -> int:
    total = sum(item["price"] * item["count"] for item in order["items"])
    total = apply_discount(total, order.get("discount", False))
    return apply_bulk_discount(total)


def apply_discount(total: int, has_discount: bool) -> int:
    return total * 0.9 if has_discount else total


def apply_bulk_discount(total: int) -> int:
    return total * 0.95 if total > BULK_DISCOUNT_THRESHOLD else total
```

Что изменилось:

- основная функция показывает последовательность шагов и не содержит вычислений;
- расчёт суммы вынесен в отдельную функцию и стал тестируемым без базы и почты;
- магические числа получили имена и вынесены в константы;
- печать в консоль заменена явным вызовом уведомления.

## Пример 3. Обработка ошибок и освобождение ресурсов

До:

```go
func loadConfig(path string) ([]byte, error) {
    f, err := os.Open(path)
    if err != nil {
        return nil, err
    }
    data, _ := io.ReadAll(f)
    var cfg Config
    if err := json.Unmarshal(data, &cfg); err != nil {
        return nil, err
    }
    return data, nil
}
```

После:

```go
func loadConfig(path string) (Config, error) {
    f, err := os.Open(path)
    if err != nil {
        return Config{}, fmt.Errorf("открытие конфигурации %s: %w", path, err)
    }
    defer f.Close()

    data, err := io.ReadAll(f)
    if err != nil {
        return Config{}, fmt.Errorf("чтение конфигурации %s: %w", path, err)
    }

    var cfg Config
    if err := json.Unmarshal(data, &cfg); err != nil {
        return Config{}, fmt.Errorf("разбор конфигурации %s: %w", path, err)
    }
    return cfg, nil
}
```

Что изменилось:

- ошибка чтения больше не игнорируется;
- файл закрывается через `defer` на всех путях выхода;
- ошибка обёрнута с контекстом и сохранением причины через `%w`;
- функция возвращает разобранный конфиг, а не сырые байты: вызывающий не должен повторять разбор.

## Как разбирать свои примеры

1. Назови запах или принцип, который нарушен.
2. Сформулируй, какую пользу даст изменение и какой риск оно несёт.
3. Покажи минимальный дифф, а не переписывание всего файла.
4. Проверь, что поведение сохранено и тесты зелёные.
