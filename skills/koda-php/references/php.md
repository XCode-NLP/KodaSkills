# Разработка на PHP

Навык задаёт практические правила написания, рефакторинга и настройки кода на PHP.
Идиомы ниже относятся к современному PHP без разделения на версии.

## Шаг 1. Определи версию PHP проекта

Прежде чем писать код, проверь установленный интерпретатор и ограничения проекта:

```sh
php -v
php -m
```

Проверь также:
- `composer.json` → `require.php` и `config.platform.php`;
- `Dockerfile`, `compose.yaml` и CI-конфигурацию (матрицу версий).

**Жёсткое правило:** используй только тот синтаксис, который поддерживает установленная версия PHP, зафиксированная в `require.php` / `config.platform.php` и подтверждённая `php -v`.
Если конструкция из примеров ниже недоступна в вашей версии, выбери совместимый вариант.

### Жизненный цикл веток PHP

На [официальной странице поддерживаемых версий PHP](https://www.php.net/supported-versions.php) найди в столбце `Branch` первые два числа из вывода `php -v`: например, для `8.4.3` нужна строка `8.4`.
Сравни текущую дату со сроками в этой строке:

- **Активная поддержка (Active support)** — по дату `Active Support Until` включительно команда PHP исправляет ошибки и уязвимости.
  Для нового проекта предпочти ветку с активной поддержкой, совместимую с зависимостями.
- **Только исправления безопасности (Security fixes only)** — после окончания активной поддержки и по дату `Security Support Until` включительно выходят только исправления критических уязвимостей.
  Рекомендуй обновление, если текущая версия старее, предлагай варианты и планируй безболезненное обновление на активно поддерживаемую ветку до этой даты.
- **Поддержка завершена (End of life, EOL)** — после `Security Support Until` команда PHP больше не выпускает исправлений для ветки.
  Если ветки нет в таблице, сверь её со [списком неподдерживаемых веток](https://www.php.net/eol.php). При подтверждённом EOL настаивай на обновлении ASAP.

Статус относится ко всей ветке, а не к конкретному выпуску. Чтобы проверить, установлены ли последние исправления, перейди по ссылке в столбце `Branch` и сравни полный номер последнего выпуска с выводом `php -v`.

После обновления PHP на сервере обязательно перезапусти все воркеры (`php-fpm`, FrankenPHP, RoadRunner) — иначе старые процессы останутся уязвимы.

## Шаг 2. Применяй идиомы PHP

### Обязательная база для всех новых файлов

- Начинай каждый PHP-файл со строгой типизации: `declare(strict_types=1);`.
- Указывай явные типы для всех параметров, возвращаемых значений, свойств и констант.
- Не используй динамические свойства — описывай все поля явно.
- Помечай параметры с паролями, токенами и ключами атрибутом `#[\SensitiveParameter]`, чтобы они не попадали в стектрейсы.

### Возможности современного PHP

- **Типизация и контракты:** `readonly`-свойства и `readonly class`, `never`, объединения и пересечения типов (`A&B`), DNF-типы `(A&B)|null`, автономные типы `true`/`false`/`null`, типизированные константы классов, `#[\Override]`.
- **Перечисления и сопоставление:** backed/pure `enum`, `match`, `final`-константы.
- **Функции и вызовы:** first-class callable `trim(...)`, именованные аргументы, `new Foo()->bar()` без скобок.
- **Встроенные средства:** `json_validate()`, `Random\Randomizer` (`getBytesFromString`, `getFloat`), `array_find`/`array_any`/`array_all`, `array_first()`/`array_last()`, встроенное URI-расширение (`Uri\Rfc3986\Uri`, `Uri\WhatWg\Url`).
- **Синтаксис и атрибуты:** property hooks (`get`/`set`), asymmetric visibility (`public private(set)`), pipe-оператор `|>`, клонирование с изменениями `clone($obj, ['prop' => $val])`, `#[\Deprecated]`, `#[\NoDiscard]`.

### Пример: базовый стиль

```php
<?php

declare(strict_types=1);

namespace App\Billing;

enum PaymentStatus: string
{
    case Pending = 'pending';
    case Paid = 'paid';
    case Failed = 'failed';
}

final readonly class PaymentResult
{
    public function __construct(
        public string $id,
        public PaymentStatus $status,
        public int $amountMinor,
    ) {}

    public function label(): string
    {
        return match ($this->status) {
            PaymentStatus::Pending => 'Ожидает оплаты',
            PaymentStatus::Paid => 'Оплачен',
            PaymentStatus::Failed => 'Ошибка оплаты',
        };
    }
}

final class GatewayClient implements PaymentGateway
{
    public function __construct(
        #[\SensitiveParameter]
        private readonly string $apiKey,
    ) {}

    #[\Override]
    public function charge(string $orderId, int $amountMinor): PaymentResult
    {
        return new PaymentResult(
            id: $orderId,
            status: PaymentStatus::Paid,
            amountMinor: $amountMinor,
        );
    }
}
```

### Пример: современные конструкции

```php
<?php

declare(strict_types=1);

// Property hooks и asymmetric visibility
final class UserProfile
{
    public private(set) string $email {
        set => mb_strtolower(trim($value));
    }

    public function __construct(string $email)
    {
        $this->email = $email;
    }
}

// Pipe-оператор, clone with, встроенное URI-расширение
$slug = $rawTitle
    |> trim(...)
    |> mb_strtolower(...)
    |> (static fn (string $s): string => preg_replace('/[^a-z0-9]+/u', '-', $s) ?? '');

$updated = clone($paymentResult, ['status' => PaymentStatus::Paid]);
$uri = new \Uri\Rfc3986\Uri('https://example.com/api/v1/orders?page=2');
```

## Шаг 3. Безопасные практики в стандартных операциях

### Обработка ошибок и исключений

- Строй чёткую иерархию доменных исключений (`DomainException`, `RuntimeException`) вместо возврата `false`/`null` на сбойных путях.
- Не подавляй ошибки оператором `@`.
- Не перехватывай `\Throwable` молча — либо логируй с контекстом и возвращай контролируемый ответ на границе приложения, либо пробрасывай дальше.

### База данных (PDO)

- Работай только через параметризованные подготовленные выражения; никогда не подставляй переменные в SQL-строку.
- Всегда задавай кодировку `utf8mb4` в DSN и отключай эмуляцию подготовленных выражений — это защищает в том числе от SQL-инъекций в многобайтовых кодировках вроде `gb18030`.

```php
$pdo = new \PDO(
    dsn: 'mysql:host=127.0.0.1;dbname=app;charset=utf8mb4',
    username: $user,
    password: $password,
    options: [
        \PDO::ATTR_ERRMODE => \PDO::ERRMODE_EXCEPTION,
        \PDO::ATTR_EMULATE_PREPARES => false,
        \PDO::ATTR_DEFAULT_FETCH_MODE => \PDO::FETCH_ASSOC,
    ],
);
```

- Если имена таблиц, столбцов или направление сортировки (`ASC`/`DESC`) приходят снаружи, ограничивай их жёстким белым списком через `match` или `enum`.

### JSON

- Всегда передавай флаг `JSON_THROW_ON_ERROR` и в `json_encode()`, и в `json_decode()`:

```php
/** @var array<string, mixed> $payload */
$payload = json_decode($rawBody, associative: true, flags: JSON_THROW_ON_ERROR);
$encoded = json_encode($payload, flags: JSON_THROW_ON_ERROR | JSON_UNESCAPED_UNICODE);
```

- Если нужно только проверить валидность JSON без разбора в массив, используй `json_validate($rawBody)`.

### Даты и время

- Используй только `\DateTimeImmutable` с явной таймзоной (`new \DateTimeZone('UTC')`). Не используй мутабельный `\DateTime`.
- Для тестируемого времени внедряй `Psr\Clock\ClockInterface` ([PSR-20](psr/psr-20.md)) вместо прямых вызовов `new \DateTimeImmutable()`.

### Криптография, секреты и сериализация

- **Случайные значения:** только `random_bytes()` / `random_int()` / `Random\Randomizer`. Никогда не используй `rand()`, `mt_rand()`, `uniqid()` для токенов, ID сессий или ключей.
- **Пароли:** `password_hash($password, PASSWORD_ARGON2ID)` и `password_verify($password, $hash)` (с проверкой `password_needs_rehash()`).
- **Сравнение секретов и подписей:** только `hash_equals($expected, $actual)` (защита от timing-атак).
- **Отказ от `unserialize()`:** никогда не вызывай `unserialize()` на данных от клиента, из кук, очередей или внешнего API — используй JSON. Если формат вынуждает десериализовать внутренние данные, обязательно передавай `['allowed_classes' => false]`.
- **Оболочка и почта:** избегай `exec`/`shell_exec`/`system`/`passthru`; при необходимости экранируй каждый аргумент через `escapeshellarg()`, держи системную локаль в `C`/`UTF-8` и не передавай внешний ввод в 5-й аргумент `mail()`.

## Шаг 4. Базовые настройки `php.ini` для продакшена

Используй **PHP-FPM** вместо Apache `mod_php`: `mod_php` выполняет PHP внутри процесса веб-сервера и исторически получает критические уязвимости, затрагивающие именно этот SAPI.

Минимальный защищённый профиль `php.ini` для продакшена:

```ini
; Ошибки и трассировки
display_errors = 0
display_startup_errors = 0
log_errors = 1
zend.exception_ignore_args = 1

; Сокрытие информации и защита веб-SAPI
expose_php = 0
cgi.fix_pathinfo = 0
register_argc_argv = 0

; Сессии
session.upload_progress.enabled = 0
session.use_strict_mode = 1
session.cookie_httponly = 1
session.cookie_secure = 1
session.cookie_samesite = Lax

; OPcache (продакшен: сброс кэша при деплое)
opcache.enable = 1
opcache.validate_timestamps = 0
opcache.jit = disable
opcache.jit_buffer_size = 0
```

Почему эти директивы критичны:
- `zend.exception_ignore_args = 1` — предотвращает утечку паролей, токенов и персональных данных через аргументы в логах исключений.
- `session.upload_progress.enabled = 0` — отключает запись прогресса загрузки в файлы сессий (регулярный вектор атак и DoS).
- `register_argc_argv = 0` — закрывает класс атак с подменой CLI-аргументов через HTTP-запрос (например, в `symfony/runtime`).
- `opcache.jit = disable` — держи JIT выключенным, если нет профилированной необходимости: включённый JIT расширяет поверхность атаки на память процесса PHP.

## Смежные задачи

Используй разделы [Composer](composer.md), [проверки качества](quality-tools.md), [аудита безопасности](security-audit.md), [профилирования SPX](spx.md), [FFI](ffi.md), [веб-серверов](web-servers.md), [FrankenPHP](frankenphp.md), [Swoole](swoole.md), [RoadRunner](roadrunner.md), [Temporal](temporal.md) и [Docker](docker.md). Для тестов также доступен отдельный навык `phpunit-skill`.

## Чек-лист перед сдачей

- [ ] Версия PHP проверена (`php -v`, `composer.json` → `require.php` / `config.platform.php`); использованный синтаксис поддерживается установленной версией.
- [ ] Срок поддержки ветки и актуальность патча проверены по [данным PHP](https://www.php.net/supported-versions.php).
- [ ] Во всех новых и изменённых файлах присутствует `declare(strict_types=1);` и явная типизация.
- [ ] Все SQL-запросы параметризованы через PDO с `ATTR_EMULATE_PREPARES => false` и `charset=utf8mb4`.
- [ ] В `json_encode`/`json_decode` передан `JSON_THROW_ON_ERROR`, для дат используется `DateTimeImmutable`, для секретов — `random_bytes`/`PASSWORD_ARGON2ID`/`hash_equals`/`#[\SensitiveParameter]`.
- [ ] В коде нет `unserialize()` на недоверенных данных и подавления ошибок через `@`.
- [ ] Если правился `php.ini`, выставлены `zend.exception_ignore_args=1`, `session.upload_progress.enabled=0`, `display_errors=0`, `cgi.fix_pathinfo=0`, `expose_php=0`, `opcache.validate_timestamps=0` и `opcache.jit=disable`.
- [ ] Синтаксис проверен (`php -l`), статический анализ и тесты пройдены.
