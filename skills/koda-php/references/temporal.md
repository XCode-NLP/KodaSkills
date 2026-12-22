# Temporal PHP SDK и RoadRunner

Temporal — платформа для надёжного выполнения распределённых рабочих процессов (workflows). PHP SDK (`temporal/sdk`) работает через RoadRunner (`spiral/roadrunner`): Go-бинарник `rr` держит пул долгоживущих PHP-воркеров и общается с Temporal Server по gRPC. Документацию и версии сверяй с [документацией Temporal PHP SDK](https://docs.temporal.io/develop/php) и [репозиторием sdk-php](https://github.com/temporalio/sdk-php).

## Шаг 1. Проверь окружение и установи зависимости

```sh
php -v
php -m | grep -E '^(sockets|grpc|protobuf)$' || true
rr version 2>/dev/null || true
composer show temporal/sdk 2>/dev/null || true
```

Установи SDK и CLI RoadRunner:

```sh
composer require temporal/sdk
composer require spiral/roadrunner-cli
./vendor/bin/rr get-binary
```

Для локального стенда подними Temporal Server (Temporal CLI dev server, `temporalite` или совместимый тестовый сервер) либо используй Temporal Cloud. Для продакшена проверь TLS/mTLS и параметры подключения к серверу. Не коммить адреса, ключи и пароли в `.rr.yaml`.

## Шаг 2. Настрой `.rr.yaml` для Temporal

```yaml
version: "3"

rpc:
  listen: tcp://127.0.0.1:6001

server:
  command: "php worker.php"
  relay: pipes

temporal:
  address: "${TEMPORAL_ADDRESS:-127.0.0.1:7233}"
  namespace: "${TEMPORAL_NAMESPACE:-default}"
  activities:
    num_workers: 4
    max_jobs: 500
    allocate_timeout: 60s
    destroy_timeout: 60s
    supervisor:
      max_worker_memory: 128
```

Запуск воркера:

```sh
./rr serve -c .rr.yaml
```

Для TLS/mTLS добавь параметры сертификатов в секцию `temporal.tls` (имена параметров сверяй с документацией плагина своей версии). В PHP-клиенте используй `ServiceClient::createSSL(...)` и передавай ключи через переменные окружения или секрет-менеджер.

## Шаг 3. Раздели Workflow и Activity

Temporal разделяет бизнес-логику на два строго изолированных слоя:

- **Workflow** — детерминированный оркестратор. Его состояние восстанавливается через воспроизведение (replay) истории событий из Temporal Server.
- **Activity** — обычные PHP-методы с побочными эффектами: HTTP-запросы, SQL, работа с файлами, отправка писем и сообщений в очереди.

В PHP-стеке воркер запускается под управлением RoadRunner, который держит пул долгоживущих PHP-процессов и общается с Temporal Server по gRPC.

## Шаг 4. Соблюдай детерминизм в Workflow

При replay код Workflow выполняется повторно с самого начала и обязан принимать те же самые решения и порождать ту же последовательность команд. Нарушение приводит к `NonDeterminismException` и зависанию выполнения.

| Запрещено в Workflow | Обязательная замена в `Temporal\Workflow` |
|---|---|
| `time()`, `date()`, `microtime()`, `new DateTimeImmutable()` | `Workflow::now()` |
| `rand()`, `mt_rand()`, `random_int()`, `random_bytes()`, `uniqid()` | `Workflow::uuid4()` или `Workflow::sideEffect(...)` |
| `sleep()`, `usleep()` | `yield Workflow::timer(...)` |
| Прямые запросы к БД, HTTP, Redis, файловой системе, `getenv()` | Выноси в **Activity** или оборачивай дешёвое чтение в `Workflow::sideEffect(...)` |
| Глобальное и `static` изменяемое состояние между запусками | Только локальные поля экземпляра Workflow |
| Бесконтрольное изменение логики уже запущенных workflow | Версионирование через `Workflow::getVersion('change-id', Workflow::DEFAULT_VERSION, 1)` |

Для ожидания условий и внешних событий используй `yield Workflow::await(fn(): bool => $this->approved)` или `Workflow::awaitWithTimeout(...)`.

## Шаг 5. Проектируй Activity идемпотентными

Каждая Activity может выполниться более одного раза (at-least-once) при сбое сети или воркера — проектируй её идемпотентной: передавай ключ идемпотентности, например `Workflow::getInfo()->execution->getID()`.

Всегда задавай явные `ActivityOptions`:

- `startToCloseTimeout` (обязателен, либо `scheduleToCloseTimeout`) — максимальное время одной попытки;
- `RetryOptions` — стратегия повторов и `nonRetryableErrorTypes` для бизнес-ошибок (например, невалидные данные, отказ в оплате), которые бессмысленно повторять;
- `heartbeatTimeout` и регулярный вызов `Activity::heartbeat($progress)` — обязателен для длительных задач (импорт, обработка файлов), чтобы Temporal быстро обнаруживал упавший воркер и возобновлял задачу с контрольной точки.

```php
use Carbon\CarbonInterval;
use Temporal\Activity\ActivityOptions;
use Temporal\Common\RetryOptions;
use Temporal\Workflow;

$activity = Workflow::newActivityStub(
    PaymentActivityInterface::class,
    ActivityOptions::new()
        ->withStartToCloseTimeout(CarbonInterval::seconds(30))
        ->withHeartbeatTimeout(CarbonInterval::seconds(10))
        ->withRetryOptions(
            RetryOptions::new()
                ->withInitialInterval(CarbonInterval::seconds(1))
                ->withBackoffCoefficient(2.0)
                ->withMaximumAttempts(5)
                ->withNonRetryableExceptions([InvalidCardException::class])
        )
);
```

## Шаг 6. Сигналы, запросы, обновления и Saga

- `#[SignalMethod]` — асинхронное изменение состояния работающего Workflow (не возвращает результат).
- `#[QueryMethod]` — синхронное чтение состояния без побочных эффектов и без `yield`.
- `#[UpdateMethod]` — синхронное изменение состояния с валидацией (`#[UpdateValidatorMethod]`) и возвратом результата вызывающему клиенту.

Saga (компенсации): регистрируй компенсирующие действия по мере успешных шагов и выполняй их в обратном порядке внутри `catch (\Throwable $e)`:

```php
$compensations = [];

try {
    yield $inventory->reserve($orderId);
    $compensations[] = fn() => $inventory->release($orderId);

    yield $billing->charge($orderId, $amount);
    $compensations[] = fn() => $billing->refund($orderId, $amount);

    yield $shipping->schedule($orderId);
} catch (\Throwable $e) {
    foreach (array_reverse($compensations) as $compensate) {
        yield $compensate();
    }
    throw $e;
}
```

Для компенсаций используй `Workflow::asyncDetached(...)`, если откат должен выполниться даже при отмене (cancellation) основного Workflow.

## Шаг 7. Тестируй Workflow и Activity

1. **Unit-тесты Activity** — тестируй как обычные PHP-классы с PHPUnit, подменяя внешние клиенты моками.
2. **Тесты Workflow с `Temporal\Testing\ActivityMocker` и тестовым сервером** — проверяй оркестрацию, таймеры (time-skipping), сигналы, ретраи и компенсации Saga без реальных внешних вызовов:

```sh
vendor/bin/phpunit --testsuite=Workflow
```

В `setUp()` теста инициализируй `ActivityMocker` и регистрируй ожидания (`expectCompletion`, `expectFailure`), а в `tearDown()` очищай моки через `$this->activityMocks->clear()`.

## Шаг 8. Безопасность и эксплуатация

### Транспорт и аутентификация

- Всегда включай TLS/mTLS при подключении воркеров и клиентов к Temporal Server или Temporal Cloud.
- API-ключи Temporal Cloud передавай через переменные окружения или секрет-менеджер, никогда не коммить их в `.rr.yaml` и не логируй.

### Защита данных в истории Workflow

- История событий Temporal хранится в БД сервера и отображается в Web UI. Не передавай в аргументы и результаты Workflow/Activity открытые PII, пароли, токены и платёжные данные.
- Передавай идентификаторы или ссылки на зашифрованное хранилище либо шифруй payload прозрачно через кастомный `DataConverter` или Payload Codec (AES-GCM и ротация ключей через KMS).

### Изоляция воркеров и RoadRunner

- Разделяй критичные и ненадёжные задачи по разным Task Queues и запускай воркеры с минимальными привилегиями (отдельный непривилегированный пользователь, ограниченные сетевые политики).
- Задавай `max_jobs` и `supervisor.max_worker_memory` в `.rr.yaml`, чтобы долгоживущие PHP-процессы периодически перезапускались и не копили утечки.
- **RoadRunner HTTP (`spiral/roadrunner-http ≥ 3.6.1`):** если тот же инстанс RoadRunner обслуживает HTTP-запросы, обнови `spiral/roadrunner-http` до `≥ 3.6.1` — версия закрывает уязвимость `PKSA-bn3k-64p6-m14n` (подмена proxy-заголовков через подчёркивания, например `X_Forwarded_For` → `X-Forwarded-For`), а также обрезай заголовок `Proxy` для защиты от HTTPoxy.
- **Symfony PSR-7 Bridge:** при использовании `symfony/psr-http-message-bridge` с RoadRunner проверь наличие фикса `CVE-2026-149647`.
- **Рантайм PHP:** воркеры должны работать на актуальном пропатченном PHP 8.x; проверяй окружение и зависимости по разделу «Аудит безопасности» навыка `koda-php`.

## Шаг 9. Диагностика

```sh
# Список воркеров и статус
./rr workers -c .rr.yaml

# Перезагрузка воркеров
./rr reset -c .rr.yaml

# Логи RoadRunner
./rr serve -c .rr.yaml
```

Проверь, что:

- Temporal Server доступен из контейнера или хоста по адресу из `TEMPORAL_ADDRESS`;
- namespace существует и воркер зарегистрирован в нужной Task Queue;
- сертификаты TLS действительны и не истекли;
- в логах воркера нет ошибок подключения, `NonDeterminismException` и таймаутов;
- после обновления PHP, RoadRunner и SDK воркеры перезапущены.

## Чек-лист перед сдачей

- [ ] Код Workflow строго детерминирован: нет `time()`/`date()`/`rand()`/I/O/мутируемых `static`-свойств; используются `Workflow::now()`, `Workflow::uuid4()`, `Workflow::timer()`, `Workflow::sideEffect()`, `Workflow::getVersion()`.
- [ ] Все Activity идемпотентны; настроены `startToCloseTimeout` (или `scheduleToCloseTimeout`), `RetryOptions` с `nonRetryableErrorTypes`, а для длительных задач — `heartbeatTimeout` и `Activity::heartbeat()`.
- [ ] Компенсации Saga выполняются в обратном порядке; при отмене используется `Workflow::asyncDetached`.
- [ ] Подключение к Temporal Server защищено TLS/mTLS; секреты и PII не попадают в открытом виде в историю Workflow (используются ссылки или шифрующий `DataConverter`/Payload Codec).
- [ ] В `.rr.yaml` настроены `num_workers`, `max_jobs` и `supervisor.max_worker_memory`; воркеры изолированы по Task Queues и работают от непривилегированного пользователя.
- [ ] При наличии HTTP-слоя RoadRunner обновлён `spiral/roadrunner-http ≥ 3.6.1` (`PKSA-bn3k-64p6-m14n`), учтён `CVE-2026-149647` (Symfony PSR-7 bridge), PHP 8.x пропатчен.
- [ ] Написаны и проходят unit-тесты Activity и тесты Workflow (через `ActivityMocker` и тестовый сервер).
- [ ] Секреты не хранятся в `.rr.yaml`, логах и образе; версии RoadRunner, SDK и PHP сверены с актуальными бюллетенями.

## Справочники

- [Документация Temporal PHP SDK](https://docs.temporal.io/develop/php)
- [Репозиторий temporalio/sdk-php](https://github.com/temporalio/sdk-php)
- [Документация Temporal](https://docs.temporal.io/)
- [RoadRunner](roadrunner.md)
- [Аудит безопасности](security-audit.md)
