# RoadRunner: сервер приложений и воркеры PHP

RoadRunner — высокопроизводительный сервер приложений и менеджер процессов на Go с плагинами. Он держит пул долгоживущих PHP-воркеров и умеет обслуживать HTTP(S)/2/3, FastCGI, очереди, gRPC, KV, метрики и Temporal. RoadRunner часто используют как альтернативу связке Nginx + PHP-FPM, а также как транспорт для Temporal PHP SDK. Документацию и актуальные версии сверяй с [docs.roadrunner.dev](https://docs.roadrunner.dev/) и [релизами](https://github.com/roadrunner-server/roadrunner/releases).

## Шаг 1. Проверь окружение и установи RoadRunner

```sh
php -v
php -m | grep -E '^(sockets|curl|zip)$' || true
rr version 2>/dev/null || true
```

Для запуска RoadRunner нужны расширения PHP `sockets`, а для автоматического скачивания бинарника через Composer — `curl` и `zip`. Проверь версию PHP и расширений в том же окружении, где будет работать сервер.

Способы установки:

- готовый бинарник с [GitHub Releases](https://github.com/roadrunner-server/roadrunner/releases);
- через Composer:

```sh
composer require spiral/roadrunner-cli
./vendor/bin/rr get-binary
```

- в Docker — скопировать бинарник из официального образа, например `ghcr.io/roadrunner-server/roadrunner:3.5.0` (версию зафиксируй и обновляй по бюллетеням):

```dockerfile
FROM ghcr.io/roadrunner-server/roadrunner:3.5.0 AS roadrunner
FROM php:8.4-cli

COPY --from=roadrunner /usr/bin/rr /usr/local/bin/rr
```

Проверь установку:

```sh
rr version
```

Не запускай `curl ... | sh` в продакшене без проверки контрольной суммы и источника. Бинарник `rr` и PHP-воркеры должны работать от непривилегированного пользователя.

## Шаг 2. Настрой `.rr.yaml`

Минимальная конфигурация:

```yaml
version: '3'

rpc:
  listen: tcp://127.0.0.1:6001

server:
  command: "php worker.php"
  relay: pipes

http:
  address: "0.0.0.0:8080"

logs:
  level: error
```

Пример для HTTP с пулом воркеров и статикой:

```yaml
version: '3'

rpc:
  listen: tcp://127.0.0.1:6001

server:
  command: "php worker.php"
  relay: pipes
  env:
    APP_ENV: production

http:
  address: "0.0.0.0:8080"
  access_logs: false
  max_request_size: 16
  middleware: [ "static", "headers", "compression" ]
  compression:
    encodings: [ "zstd", "br", "gzip" ]
  static:
    dir: "public"
    forbid: [ ".php", ".htaccess", ".env" ]
  pool:
    num_workers: 4
    max_jobs: 500
    max_queue_size: 1000
    allocate_timeout: 60s
    destroy_timeout: 60s
    supervisor:
      max_worker_memory: 128

logs:
  mode: production
  level: info
  encoding: json
```

В RoadRunner 3 для сжатия ответов используется middleware `compression`; перечислять `gzip` или `zstd` в `http.middleware` не нужно. Имена middleware и параметры сверяй с документацией своей версии.

Основные разделы:

| Раздел | Назначение |
|---|---|
| `rpc` | RPC-сервер для управления воркерами. Слушай только локальный интерфейс. |
| `server` | Команда запуска PHP-воркера, транспорт (`relay: pipes`), переменные окружения и таймауты. |
| `http` | HTTP-сервер: адрес, middleware, статика, пул воркеров. |
| `logs` | Режим и уровень журналирования. В продакшене не включай отладочный вывод. |
| `metrics` | Экспорт метрик, обычно на локальном адресе для Prometheus. |
| `status` | Статус-эндпоинт; не публикуй наружу. |
| `jobs` | Очереди: AMQP, Kafka, SQS, Beanstalk, NATS, in-memory и другие. |
| `kv` | Хранилища ключ-значение: Redis, Memcached, BoltDB, in-memory. |
| `temporal` | Плагин Temporal для Workflow и Activity. |
| `grpc` | gRPC-сервер. |
| `reload` | Автоматическая перезагрузка воркеров при изменении файлов в разработке. В продакшене обычно отключена. |

Правила:

- `http.pool.max_jobs` ограничивает число запросов на воркер: после лимита воркер перезапускается, что защищает от утечек памяти.
- `http.pool.supervisor.max_worker_memory` задаёт мягкий лимит памяти воркера; при его превышении воркер перезапускается после завершения текущего запроса. Рядом доступны `supervisor.ttl`, `supervisor.idle_ttl` и `supervisor.exec_ttl`.
- `allocate_timeout` и `destroy_timeout` должны быть согласованы с временем запуска приложения и таймаутами клиентов.
- `http.static.dir` должен указывать на публичный каталог. `forbid` не заменяет закрытие файлов на уровне приложения и обратного прокси, но помогает не отдавать `.php`, `.env` и служебные файлы.
- Не храни секреты в `.rr.yaml`: передавай их через переменные окружения или секреты оркестратора. Не логируй значения переменных окружения.
- В контейнере не демонизируй RoadRunner: процессом должен управлять оркестратор.

## Шаг 3. Напиши HTTP-воркер

Установи зависимости:

```sh
composer require spiral/roadrunner-http spiral/roadrunner-worker nyholm/psr7
```

Пример `worker.php`:

```php
<?php

declare(strict_types=1);

use Nyholm\Psr7\Factory\Psr17Factory;
use Nyholm\Psr7\Response;
use Spiral\RoadRunner\Http\PSR7Worker;
use Spiral\RoadRunner\Worker;

require __DIR__ . '/vendor/autoload.php';

$psrFactory = new Psr17Factory();
$worker = new PSR7Worker(
    Worker::create(),
    $psrFactory,
    $psrFactory,
    $psrFactory,
);

while ($request = $worker->waitRequest()) {
    try {
        $response = new Response(
            200,
            ['Content-Type' => 'text/plain; charset=utf-8'],
            "Hello, RoadRunner!\n",
        );

        $worker->respond($response);
    } catch (\Throwable $exception) {
        $worker->getWorker()->error((string) $exception);
    }
}
```

- `Worker::create()` создаёт воркер RoadRunner и читает параметры окружения, которые передаёт сервер.
- `PSR7Worker` принимает PSR-7/PSR-17 фабрики и возвращает PSR-7-запросы, пока воркер жив.
- Каждый запрос обрабатывай в локальных переменных; не храни состояние пользователя в статических свойствах и синглтонах.
- Ошибки логируй через `$worker->getWorker()->error(...)` и возвращай клиенту контролируемый ответ, не раскрывая трассировку и секреты.
- Закрывай соединения и файлы в `finally`. Для пулов БД и Redis настраивай переподключение после простоя.
- Не вызывай `putenv()` в обработчике запроса: переменные окружения разделяются на уровне процесса. Передавай настройки через DI или конфигурацию.
- В worker mode не используй нативные `$_SESSION` без явного хранилища и закрытия; предпочитай stateless-токены или сессии в Redis.

## Шаг 4. Подключи фреймворк

- **Symfony:** используй `spiral/roadrunner-bridge` и официальный runtime; проверь версию пакета и совместимость с Symfony.
- **Laravel:** используй `spiral/roadrunner-laravel` или Laravel Octane с RoadRunner; следуй правилам Octane для сброса состояния.
- **Пользовательское приложение:** PSR-7/PSR-15 middleware и `PSR7Worker` достаточно, если приложение уже работает с PSR-7. Не смешивай несколько runtime в одном воркере.

В долгоживущих воркерах (RoadRunner, FrankenPHP, Swoole) действуют общие правила: сбрасывай сервисы с состоянием, не держи `Request` в синглтонах, закрывай дескрипторы и соединения, контролируй память. См. [руководство по FrankenPHP](frankenphp.md) и [руководство по Swoole](swoole.md).

## Шаг 5. Очереди, KV, gRPC, метрики и Temporal

- **Очереди (`jobs`):** воркеры-потребители запускаются тем же `rr serve`. Задавай число воркеров, `max_jobs`, таймауты и стратегию повторов; не теряй сообщения при ошибках.
- **KV (`kv`):** используй для кэша и небольших разделяемых данных; не храни единственную копию важных данных.
- **gRPC (`grpc`):** для бинарного протокола и высокой нагрузки; проверь наличие `protobuf` и TLS.
- **Метрики (`metrics`):** экспортируй на локальный адрес и закрывай от внешнего доступа; не включай в метки персональные данные и секреты.
- **Temporal (`temporal`):** плагин RoadRunner запускает воркеры Temporal PHP SDK. Настройка, детерминизм Workflow и Activity — в [руководстве по Temporal](temporal.md).

## Шаг 6. Запуск, перезагрузка и диагностика

```sh
# Запуск сервера
./rr serve -c .rr.yaml

# Список воркеров
./rr workers -c .rr.yaml

# Перезагрузка воркеров без остановки сервера
./rr reset -c .rr.yaml

# Остановка
./rr stop

# Проверка ответа и портов
curl -i http://127.0.0.1:8080/
ss -ltnp | grep -E ':(8080|6001)\b' || true
```

Для отладки конфигурации используй `./rr serve -c .rr.yaml -o logs.level=debug` и логи RoadRunner. В продакшене отладочный режим выключай.

Если воркер не запускается или падает с `EOF`, проверь:

- установлены ли расширения `sockets`, `curl`, `zip`;
- запускается ли `php worker.php` напрямую без ошибок;
- совпадает ли `server.command` с реальным путём к воркеру;
- видны ли ошибки в логах RoadRunner и PHP;
- не занят ли порт `8080` или `6001`;
- не превышены ли таймауты `allocate_timeout` и `destroy_timeout`.

## Шаг 7. Безопасность

- Обновляй RoadRunner и PHP-пакеты по бюллетеням. Для HTTP-слоя RoadRunner используй `spiral/roadrunner-http ≥ 3.6.1`: версия закрывает `PKSA-bn3k-64p6-m14n` (подмена proxy-заголовков через подчёркивания, например `X_Forwarded_For` → `X-Forwarded-For`). Обрезай заголовок `Proxy` для защиты от HTTPoxy.
- При использовании `symfony/psr-http-message-bridge` с RoadRunner проверь наличие исправления `CVE-2026-149647`.
- Не публикуй `rpc`, `metrics` и `status` в интернет. RPC-порт `6001` должен быть доступен только локально или доверенной сети.
- Не запускай RoadRunner от `root`; ограничивай права на файлы и каталоги, не давай воркерам лишние возможности.
- Закрывай `.env`, `.git`, `composer.json`, `vendor/` и резервные копии на уровне `http.static.forbid` и обратного прокси; проверяй ответами `curl`.
- Настраивай TLS на RoadRunner или обратном прокси; не доверяй `X-Forwarded-*` от недоверенных адресов.
- Ограничивай размер тела запроса (`http.max_request_size`), таймауты, `max_jobs`, память воркеров (`http.pool.supervisor.max_worker_memory`) и число одновременных соединений.
- Не логируй секреты и персональные данные; в продакшене не включай отладочный режим и подробные логи запросов.
- Проверяй `composer audit --locked`, `composer validate --strict` и версии зависимостей; не используй непроверенные плагины и сторонние сборки RoadRunner.
- Для аудита PHP-рантайма и зависимостей см. [аудит безопасности](security-audit.md).

## Чек-лист перед сдачей

- [ ] Версия RoadRunner и PHP-пакетов сверена с актуальными релизами и бюллетенями; `spiral/roadrunner-http ≥ 3.6.1`, учтён `CVE-2026-149647` при использовании Symfony PSR-7 bridge.
- [ ] `rpc`, `metrics` и `status` не доступны извне; порт приложения закрыт обратным прокси или межсетевым экраном.
- [ ] В `.rr.yaml` заданы `num_workers`, `max_jobs`, `http.pool.supervisor.max_worker_memory`, `allocate_timeout`, `destroy_timeout`, `http.static.dir` и `forbid`.
- [ ] Воркер не хранит состояние запроса в статических свойствах и синглтонах, закрывает соединения и файлы, не вызывает `putenv()`.
- [ ] Секреты передаются через окружение или секреты оркестратора и не попадают в `.rr.yaml`, логи и образ.
- [ ] RoadRunner и воркеры работают от непривилегированного пользователя; в контейнере процесс не демонизируется.
- [ ] Проверены `rr serve`, `rr workers`, `rr reset`, ответы `curl`, закрытые файлы и логи.
- [ ] `composer audit --locked` проходит; после обновления PHP и RoadRunner воркеры перезапущены.

## Справочники

- [Документация RoadRunner](https://docs.roadrunner.dev/)
- [Репозиторий RoadRunner](https://github.com/roadrunner-server/roadrunner)
- [Репозиторий Temporal PHP SDK](https://github.com/temporalio/sdk-php)
- [Temporal](temporal.md)
- [FrankenPHP](frankenphp.md)
- [Swoole](swoole.md)
- [Аудит безопасности](security-audit.md)
