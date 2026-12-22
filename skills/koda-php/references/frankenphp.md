# FrankenPHP: настройка, worker mode и безопасность

FrankenPHP — сервер приложений поверх Caddy, который встраивает PHP SAPI непосредственно в Go-процесс без отдельного PHP-FPM. Наследует возможности Caddy: автоматический HTTPS, HTTP/2, HTTP/3 (QUIC), 103 Early Hints (`headers_send(103)`), встроенный хаб Mercure для real-time обновлений и сборку автономных бинарников. Директивы и версии сверяй с [документацией FrankenPHP](https://frankenphp.dev/docs/) и [релизами](https://github.com/php/frankenphp/releases).

## Шаг 1. Выбери режим работы

| Режим | Как работает | Когда выбирать |
|---|---|---|
| **Classic mode** | Изолированный запуск PHP-скрипта на каждый запрос, как PHP-FPM, но без FastCGI-прослойки. | Легаси-приложения, CMS (WordPress, Drupal), код с глобальным состоянием. |
| **Worker mode** | Приложение загружается в память один раз и обрабатывает множество запросов в цикле `frankenphp_handle_request()`. | Высоконагруженные API и сервисы на Symfony, Laravel Octane, чистом PSR-7/PSR-15. |

В worker mode память процесса живёт между запросами: забытое состояние приводит к утечкам памяти или передаче данных одного пользователя другому.

## Шаг 2. Настрой Caddyfile

Минимальный `Caddyfile` для worker mode с graceful reload:

```caddyfile
{
    frankenphp {
        num_threads {$FRANKENPHP_NUM_THREADS:auto}
    }
    # Для продакшена за внешним терминатором TLS можно отключить:
    # auto_https off
}

:80 {
    root * /app/public
    encode zstd br gzip

    php_server {
        worker {
            file /app/public/index.php
            num {$FRANKENPHP_WORKERS:4}
            # Превентивный перезапуск воркера от утечек памяти, если поддерживается сборкой.
            # Альтернатива: MAX_REQUESTS в приложении (Laravel Octane / Symfony Runtime).
        }
    }
}
```

Ключевые параметры:

- `num` — число PHP-воркеров. Начинай с `2 × vCPU` для I/O-bound и `1 × vCPU` для CPU-bound задач, затем проверяй под нагрузкой.
- `MAX_REQUESTS` (например, `500–2000`) — принудительный перезапуск воркера после N запросов для профилактики фрагментации и утечек памяти.
- Graceful reload без обрыва текущих соединений:

```sh
frankenphp reload --config /etc/caddy/Caddyfile --adapter caddyfile
```

Не отдавай через `php_server` пользовательские загрузки и каталоги, где PHP не должен исполняться. Скрытые файлы (`.env`, `.git`), конфигурации и `vendor/` закрывай на уровне `Caddyfile`; проверь это запросами `curl`, а не только конфигурацией.

## Шаг 3. Интегрируй с фреймворком

**Symfony (`runtime/frankenphp-symfony`):**

```sh
composer require runtime/frankenphp-symfony
```

```env
APP_RUNTIME=Runtime\FrankenPhpSymfony\Runtime
FRANKENPHP_WORKER_CONFIG="num 4"
MAX_REQUESTS=1000
```

**Laravel Octane (`--server=frankenphp`):**

```sh
composer require laravel/octane
php artisan octane:install --server=frankenphp
php artisan octane:frankenphp --host=0.0.0.0 --port=8000 --workers=4 --max-requests=500
```

Для Symfony проверь, что сервисы с состоянием реализуют `Symfony\Contracts\Service\ResetInterface`: контейнер вызовет `reset()` автоматически. Для Doctrine EntityManager вызывай `$em->clear()` и переоткрывай менеджер при закрытии после исключения.

Для Laravel Octane не инжектируй `Request`, `Auth` или `Config` в конструкторы синглтонов: передавай их через замыкание или контейнер на каждый запрос. Для периодических задач и очистки используй `Octane::tick(...)` и слушатели `RequestTerminated`.

## Шаг 4. Собери безопасный Docker-образ

Фиксируй актуальную версию FrankenPHP и пропатченную ветку PHP, удаляй дефолтный `index.php` и не запускай процесс от `root`:

```dockerfile
FROM dunglas/frankenphp:1.13.4-php8.4-alpine

# Удаляем дефолтный index.php с phpinfo() (CVE-2026-85733)
RUN rm -rf /app/public/*

RUN install-php-extensions pdo_pgsql opcache intl zip

WORKDIR /app

COPY docker/php.ini /usr/local/etc/php/conf.d/99-app.ini
COPY docker/Caddyfile /etc/caddy/Caddyfile
COPY --chown=www-data:www-data . /app

USER www-data
EXPOSE 8000

CMD ["frankenphp", "run", "--config", "/etc/caddy/Caddyfile", "--adapter", "caddyfile"]
```

Проверка версий внутри собранного образа:

```sh
docker run --rm my-app:latest frankenphp version
docker run --rm my-app:latest php -v
```

Номера версий в примере приведены для ориентира: сверяй актуальные минимальные безопасные версии по официальным источникам и бюллетеням. После обновления пересобирай образы с нуля (`docker build --no-cache --pull`) и проверяй, что внутри установлен пропатченный PHP.

## Шаг 5. Правила кода для worker mode

1. **Запрет мутируемого статического и глобального состояния.** Не храни кэш запросов, текущего пользователя, tenant-контекст или временные массивы в `static`-свойствах, `global`-переменных и синглтонах. Если нужен кэш на запрос — сбрасывай его после каждого запроса.
2. **Сброс сервисов после каждого запроса.** В Symfony реализуй `ResetInterface` в сервисах с внутренним состоянием. В Laravel Octane не храни `Request`, `Auth`, `Config` в синглтонах; используй `Octane::tick(...)` и слушатели `RequestTerminated`.
3. **Соединения и дескрипторы.** Закрывай открытые файловые дескрипторы, стримы и временные файлы в `finally`. Настраивай проверку живости и переподключение для пулов БД и Redis при обрыве соединения после простоя.
4. **Осторожность с `putenv()` и `$_SESSION`.** Не вызывай `putenv()` в обработчике запроса: переменные окружения разделяются на уровне процесса и могут протечь в соседние запросы. Передавай настройки через DI или объект конфигурации. Избегай нативных PHP-сессий (`$_SESSION`) в worker mode; предпочитай stateless-токены (JWT/PASETO) или явное хранилище сессий (Redis) на уровне фреймворка. Если `$_SESSION` используется, гарантируй `session_write_close()` и очистку суперглобалов в конце запроса.

## Шаг 6. Безопасность FrankenPHP

Минимальная безопасная версия FrankenPHP и исправления CVE меняются со временем. Проверяй актуальные версии по [релизам FrankenPHP](https://github.com/php/frankenphp/releases), [GitHub Security Advisories](https://github.com/advisories) и бюллетеням PHP. В таблице ниже собраны известные на момент составления навыка проблемы, которые показывают классы рисков:

| Уязвимость | CVSS | Суть | Исправлено в |
|---|---|---|---|
| `CVE-2026-128027` | 9.3 | Устаревшие системные библиотеки Alpine/PHP/Go в официальных Docker-образах | `≥ 1.1.11` (пересборка образа) |
| `CVE-2026-128014` | 9.2 | Out-of-bounds write в модуле сжатия Brotli (`encode br`) | `≥ 1.13.2` |
| `CVE-2026-128023` | 9.1 | Dot-Form Header Name Aliasing — обход аутентификации и проверок заголовков | `≥ 1.13.0` |
| `CVE-2026-24895` | 8.9 | Unicode path splitting — обход маршрутизации и исполнение не-PHP файлов | `≥ 1.11.2` |
| `CVE-2026-24894` | 8.7 | Утечка `$_SESSION` между запросами в worker mode | `≥ 1.11.2` |
| `CVE-2026-128015`, `CVE-2026-128016` | 8.3 | Use-after-free / double-free в worker mode | `≥ 1.13.4` |
| `CVE-2026-45062` | 8.1 | Обход ограничений пути / исполнение не-PHP файлов | `≥ 1.12.3` |
| `CVE-2026-82416` | 7.7 | Утечка session ID между запросами в worker mode | `≥ 1.12.5` |
| `CVE-2026-128026`, `CVE-2026-122233` | — | Утечка переменных окружения (`putenv`) и HTTP-заголовков ответа между запросами | `≥ 1.13.4` |
| `CVE-2026-85733` | — | Дефолтный `index.php` в образе раскрывает `phpinfo()` и окружение | Удалять `/app/public/index.php` в `Dockerfile` |

Дополнительные меры защиты:

- запрети доступ к скрытым файлам (`.env`, `.git`), конфигурациям и `vendor/` на уровне `Caddyfile`;
- не храни пользовательские загрузки внутри `root` с правом исполнения PHP: отдавай их через объектное хранилище или отдельный `file_server` без `php_server`;
- не запускай FrankenPHP от `root`, ограничивай права на записываемые каталоги;
- проверяй, что в образе установлен пропатченный PHP 8.x (включая исправления `CVE-2026-109618` и `CVE-2026-109619`);
- для полного аудита PHP-рантайма, расширений и зависимостей используй раздел «Аудит безопасности» навыка `koda-php`.

## Шаг 7. Проверка и диагностика

```sh
# Версия и сборка
frankenphp version
docker compose exec app frankenphp version

# Проверка конфигурации Caddyfile
frankenphp validate --config /etc/caddy/Caddyfile --adapter caddyfile

# Проверка ответа и закрытых файлов
curl -i http://localhost:8000/
curl -i http://localhost:8000/.env
curl -i http://localhost:8000/composer.json

# Логи и перезагрузка
docker compose logs -f app
frankenphp reload --config /etc/caddy/Caddyfile --adapter caddyfile
```

При утечке памяти сравни RSS после серии запросов: рост должен стабилизироваться. Если память растёт, проверь статические свойства, глобальные переменные, незакрытые соединения и кэши, а также увеличь частоту перезапуска воркеров (`MAX_REQUESTS`).

## Чек-лист перед сдачей

- [ ] Версия FrankenPHP и PHP сверена с актуальными релизами и бюллетенями; Docker-образ пересобран с нуля.
- [ ] Дефолтный `index.php` с `phpinfo()` удалён из образа; контейнер работает под непривилегированным пользователем.
- [ ] В `Caddyfile` заданы адекватные `num` и лимит запросов для защиты от утечек памяти; проверен `frankenphp reload`.
- [ ] В worker mode нет мутируемого `static`/`global` состояния между запросами; сервисы с состоянием реализуют `ResetInterface` (Symfony) или сбрасываются в Laravel Octane.
- [ ] Обработчики запросов не вызывают `putenv()`, закрывают дескрипторы и соединения и не допускают утечки `$_SESSION`.
- [ ] Закрыты `.env`, `.git`, `vendor/` и пользовательские загрузки; проверено ответами `curl`.
- [ ] Проведён нагрузочный прогон на утечку памяти: рост RSS после серии запросов стабилен.

## Справочники

- [Документация FrankenPHP](https://frankenphp.dev/docs/)
- [Репозиторий FrankenPHP](https://github.com/php/frankenphp)
- [Документация Caddy](https://caddyserver.com/docs/)
- [Веб-серверы и PHP-FPM](web-servers.md)
- [Docker и Xdebug](docker.md)
- [Аудит безопасности](security-audit.md)
