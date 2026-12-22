# PHP в Docker: PHP-FPM, веб-сервер, Xdebug и безопасность

Руководство по сборке образа PHP, запуску PHP-FPM с Nginx или Caddy в `docker compose`, отладке через Xdebug и безопасной эксплуатации контейнеров. Команды и синтаксис сверяй с [документацией Docker](https://docs.docker.com/) и [официальных образов PHP](https://hub.docker.com/_/php).

## Шаг 1. Проверь окружение и выбери образ

```sh
docker version
docker compose version
docker info --format '{{.ServerVersion}}'
```

Основные официальные образы:

| Образ | Когда использовать |
|---|---|
| `php:<версия>-fpm` или `php:<версия>-fpm-alpine` | PHP-FPM с Nginx, Caddy или другим фронтендом. Предпочтительный вариант для продакшена. |
| `php:<версия>-cli` | CLI-скрипты, воркеры очередей, консольные команды. |
| `php:<версия>-apache` | Apache с `mod_php`. Для нового проекта не рекомендуется; предпочти PHP-FPM. |
| `php:<версия>-zts` | Потокобезопасная сборка для расширений, которым нужен ZTS. Не выбирай без необходимости. |

Фиксируй точную версию образа или digest, а не `latest`. Обновляй базовый образ после выхода исправлений безопасности PHP. Проверяй, что версия PHP соответствует `composer.json` (`require.php`, `config.platform.php`) и матрице CI.

Не запускай в одном контейнере и веб-сервер, и PHP-FPM, если можно разделить их на сервисы. Исключение — небольшой стенд или FrankenPHP, который объединяет возможности Caddy и PHP.

## Шаг 2. Собери образ PHP-FPM

Пример многоэтапной сборки. Номера версий приведены для примера: зафиксируй актуальные и проверь их по официальным источникам.

```dockerfile
# syntax=docker/dockerfile:1.7
FROM composer:2.8.12 AS composer

FROM php:8.4.29-fpm-alpine AS base

RUN apk add --no-cache icu-libs \
    && apk add --no-cache --virtual .build-deps $PHPIZE_DEPS icu-dev \
    && docker-php-ext-install -j"$(nproc)" intl pdo_mysql opcache \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && apk del .build-deps

WORKDIR /app

COPY --from=composer /usr/bin/composer /usr/bin/composer
COPY composer.json composer.lock ./

RUN --mount=type=cache,target=/tmp/composer-cache \
    COMPOSER_CACHE_DIR=/tmp/composer-cache \
    composer install \
      --no-dev \
      --prefer-dist \
      --no-interaction \
      --no-scripts \
      --no-autoloader

COPY . .
RUN composer dump-autoload --no-dev --optimize --classmap-authoritative \
    && mkdir -p var/cache var/log \
    && chown -R www-data:www-data var

COPY docker/php/php.ini /usr/local/etc/php/conf.d/99-app.ini
COPY docker/php/www.conf /usr/local/etc/php-fpm.d/zz-app.conf

EXPOSE 9000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD php -r 'exit(@fsockopen("127.0.0.1", 9000) ? 0 : 1);'
```

Правила сборки:

- Сначала копируй `composer.json` и `composer.lock`, затем исходники: слой зависимостей кэшируется отдельно. Подробнее — в [руководстве по Composer](composer.md).
- `RUN --mount=type=cache` требует BuildKit. В современных Docker Engine и Docker Compose он включён по умолчанию; если нет, задай `DOCKER_BUILDKIT=1` или используй builder с BuildKit.
- В продакшене используй `composer install --no-dev --prefer-dist --no-interaction --optimize-autoloader --classmap-authoritative`. Флаг `--classmap-authoritative` подходит, только если все классы соответствуют PSR-4/classmap и не создаются динамически.
- Не оставляй компиляторы и `-dev` пакеты в финальном образе. Удаляй временные зависимости (`apk del .build-deps`).
- `docker-php-ext-install` и `docker-php-ext-enable` — штатные команды официальных образов. Версии расширений из PECL фиксируй (`pecl install redis-<версия>`), чтобы сборка была воспроизводимой.
- Не копируй `.env`, `.git`, тесты, дампы и секреты. Создай `.dockerignore`.
- Не задавай секреты через `ARG` или `ENV` в Dockerfile: они попадают в историю образа и метаданные. Передавай их при запуске через `env_file`, `secrets` или внешнее хранилище секретов.
- Для записи приложению нужны только каталоги вроде `var/cache`, `var/log`, `storage`; выдавай права только им, а не всему `/app`.

Пример `.dockerignore`:

```text
.git
.gitignore
.env
.env.*
vendor
node_modules
var
tests
phpunit.xml*
phpstan.neon*
.phpmd.xml
.php-cs-fixer*
compose*.yaml
```

Пример `docker/php/php.ini` (адаптируй под версию и настройки приложения):

```ini
expose_php = 0
display_errors = 0
display_startup_errors = 0
log_errors = 1
zend.exception_ignore_args = 1
cgi.fix_pathinfo = 0
session.upload_progress.enabled = 0
session.use_strict_mode = 1
session.cookie_httponly = 1
session.cookie_secure = 1
session.cookie_samesite = Lax
opcache.enable = 1
opcache.validate_timestamps = 0
opcache.jit = disable
opcache.jit_buffer_size = 0
```

`session.cookie_secure = 1` требует HTTPS. Для локального HTTP-стенда значение можно временно изменить, но не оставляй его отключённым в продакшене. `opcache.validate_timestamps = 0` означает, что после деплоя нужно перезапустить PHP-FPM или перезагрузить контейнер, иначе старые файлы останутся в кэше.

Пример `docker/php/www.conf` для пула FPM:

```ini
[www]
user = www-data
group = www-data
listen = 9000

pm = dynamic
pm.max_children = 20
pm.start_servers = 4
pm.min_spare_servers = 2
pm.max_spare_servers = 8
pm.max_requests = 500

request_terminate_timeout = 60s
catch_workers_output = no
security.limit_extensions = .php

php_admin_value[display_errors] = off
php_admin_flag[log_errors] = on
php_admin_value[zend.exception_ignore_args] = 1
php_admin_value[session.upload_progress.enabled] = 0
```

В официальном образе `php-fpm` мастер-процесс стартует от `root`, а воркеры — от `www-data`. Это штатное поведение, но оно означает, что контейнер не является полностью rootless. Для полного запуска от непривилегированного пользователя используй `php:cli` с FrankenPHP, RoadRunner или другим сервером приложений либо отдельно проверяй запуск FPM от непривилегированного пользователя. Файл пула можно заменить `www.conf` целиком или положить рядом как `zz-app.conf`; после правки проверь `php-fpm -tt`.

## Шаг 3. Запусти PHP-FPM с Nginx в `docker compose`

Пример `compose.yaml`:

```yaml
services:
  php:
    build:
      context: .
      target: base
    env_file: .env
    volumes:
      - app-var:/app/var
    depends_on:
      db:
        condition: service_healthy
    networks:
      - backend
    init: true
    restart: unless-stopped
    security_opt:
      - no-new-privileges:true
    healthcheck:
      test: ["CMD", "php", "-r", "exit(@fsockopen('127.0.0.1', 9000) ? 0 : 1);"]
      interval: 30s
      timeout: 5s
      retries: 3

  nginx:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
    volumes:
      - ./public:/app/public:ro
      - ./docker/nginx/default.conf:/etc/nginx/conf.d/default.conf:ro
    depends_on:
      php:
        condition: service_healthy
    networks:
      - backend
    restart: unless-stopped
    security_opt:
      - no-new-privileges:true

  db:
    image: mysql:8.4
    environment:
      MYSQL_DATABASE: app
      MYSQL_USER: app
      MYSQL_PASSWORD: ${DB_PASSWORD}
      MYSQL_ROOT_PASSWORD: ${DB_ROOT_PASSWORD}
    volumes:
      - db-data:/var/lib/mysql
    networks:
      - backend
    healthcheck:
      test: ["CMD-SHELL", "mysqladmin ping -h 127.0.0.1 -uroot -p$$MYSQL_ROOT_PASSWORD --silent"]
      interval: 10s
      timeout: 5s
      retries: 5
    restart: unless-stopped

volumes:
  app-var:
  db-data:

networks:
  backend:
```

Правила:

- Сервис `php` не публикует порт `9000` на хост: Nginx обращается к нему по внутренней сети Docker по имени `php`.
- `SCRIPT_FILENAME` в Nginx должен указывать на путь внутри контейнера PHP, а не на путь хоста. В примере оба контейнера видят приложение в `/app`, поэтому путь `/app/public$fastcgi_script_name` корректен.
- `env_file: .env` загружает переменные в контейнер, но не в образ. Не коммить `.env` с секретами. Для продакшена используй `secrets` или внешнее хранилище.
- `depends_on` с `condition: service_healthy` ждёт готовности зависимости, но не заменяет повторные попытки подключения к БД в приложении.
- `init: true` помогает корректно обрабатывать сигналы и перезапускать дочерние процессы.
- `security_opt: no-new-privileges:true` не даёт процессам получать новые привилегии. Дополнительные ограничения (`read_only`, `cap_drop`, `tmpfs`, лимиты памяти и CPU) добавляй после проверки на стенде.
- Образы `nginx:1.27-alpine` и `mysql:8.4` приведены для примера. Зафиксируй актуальные версии или digest и обновляй их по бюллетеням.
- Если используется Unix-сокет FPM, вынеси каталог сокета в общий том и проверь права; для большинства контейнерных схем TCP по внутренней сети проще и безопаснее, если порт не опубликован наружу.

Пример `docker/nginx/default.conf`:

```nginx
server {
    listen 80;
    server_name _;
    root /app/public;
    index index.php;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ ^(.+\.php)(/.*)?$ {
        fastcgi_split_path_info ^(.+\.php)(/.*)$;
        try_files $fastcgi_script_name =404;

        fastcgi_pass php:9000;
        include fastcgi_params;

        fastcgi_param SCRIPT_FILENAME /app/public$fastcgi_script_name;
        fastcgi_param PATH_INFO $fastcgi_path_info;
        fastcgi_param HTTP_PROXY "";

        fastcgi_hide_header X-Powered-By;
        fastcgi_read_timeout 60s;
    }

    location ~ /\.(?!well-known) {
        deny all;
    }
}
```

Запуск и проверка:

```sh
docker compose up -d --build
docker compose ps
docker compose logs -f php
docker compose exec php php -v
docker compose exec php php -m
curl -i http://localhost:8080/
```

Для разовых команд используй `docker compose run --rm php ...`, например `docker compose run --rm php composer install`. Для входа в контейнер — `docker compose exec php sh`.

## Шаг 4. Добавь Xdebug только в образ для разработки

Не устанавливай Xdebug в продакшен-образ. Сделай отдельный этап `dev` на основе `base`:

```dockerfile
FROM base AS dev

RUN apk add --no-cache --virtual .build-deps $PHPIZE_DEPS \
    && pecl install xdebug \
    && docker-php-ext-enable xdebug \
    && apk del .build-deps

COPY docker/php/xdebug.ini /usr/local/etc/php/conf.d/99-xdebug.ini
```

Зафиксируй версию Xdebug (`pecl install xdebug-<версия>`), совместимую с версией PHP. Пример `docker/php/xdebug.ini` — в [`assets/docker-xdebug.ini`](../assets/docker-xdebug.ini):

```ini
; Только для локальной разработки. В продакшене Xdebug не устанавливается или выключен.
xdebug.mode=debug,develop
xdebug.start_with_request=trigger
xdebug.client_host=host.docker.internal
xdebug.client_port=9003
xdebug.discover_client_host=false
xdebug.log=/tmp/xdebug.log
xdebug.log_level=0
xdebug.output_dir=/tmp/xdebug
```

Ключевые моменты:

- `xdebug.client_host` — адрес хоста с IDE с точки зрения контейнера. `127.0.0.1` внутри контейнера указывает на сам контейнер, а не на вашу машину.
- В Docker Desktop (macOS, Windows) имя `host.docker.internal` обычно доступно автоматически. На Linux добавь в сервис `php`:

```yaml
extra_hosts:
  - "host.docker.internal:host-gateway"
```

В Podman может использоваться `host.containers.internal`; проверь документацию своего окружения.

- `xdebug.start_with_request=trigger` не запускает отладку на каждый запрос. Передай триггер параметром `?XDEBUG_TRIGGER=1`, cookie или переменной окружения `XDEBUG_TRIGGER=1`.
- `xdebug.discover_client_host=false` запрещает определять адрес отладчика по заголовку запроса. Не включай `discover_client_host=true` на стенде, доступном другим пользователям.
- Порт `9003` — порт, на котором слушает IDE. Контейнер подключается к нему исходящим соединением; публиковать `9003` у контейнера не нужно. Порт `9000` в Xdebug 2 конфликтовал с PHP-FPM, поэтому используй Xdebug 3 и порт `9003`.
- `xdebug.log` должен быть доступен на запись пользователю PHP. Для диагностики подключения временно задай `xdebug.log_level=3` и смотри `/tmp/xdebug.log`.
- На Linux контейнер обращается к хосту через шлюз Docker. Если IDE слушает только `127.0.0.1`, подключение из контейнера может не пройти; проверь, что порт доступен на интерфейсе, доступном из контейнера, и не блокируется межсетевым экраном.

Пример `compose.dev.yaml`:

```yaml
services:
  php:
    build:
      context: .
      target: dev
    volumes:
      - .:/app
    environment:
      XDEBUG_MODE: "debug,develop"
    extra_hosts:
      - "host.docker.internal:host-gateway"
```

Запуск:

```sh
docker compose -f compose.yaml -f compose.dev.yaml up -d --build
docker compose -f compose.yaml -f compose.dev.yaml exec php php --ri xdebug
docker compose -f compose.yaml -f compose.dev.yaml exec php php -i | grep -E '^xdebug\.(mode|start_with_request|client_host|client_port)'
```

`XDEBUG_MODE` из окружения имеет приоритет над `xdebug.mode` из INI-файла. Для CLI-отладки:

```sh
docker compose -f compose.yaml -f compose.dev.yaml exec \
    -e XDEBUG_MODE=debug \
    -e XDEBUG_TRIGGER=1 \
    php php script.php
```

Для покрытия кода в контейнере:

```sh
docker compose -f compose.yaml -f compose.dev.yaml exec \
    -e XDEBUG_MODE=coverage \
    php vendor/bin/phpunit --coverage-clover var/coverage/clover.xml
```

Пути в отчёте покрытия и в `launch.json` должны совпадать с путями внутри контейнера. Для VS Code пример `launch.json`:

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Listen for Xdebug (Docker)",
      "type": "php",
      "request": "launch",
      "port": 9003,
      "pathMappings": {
        "/app": "${workspaceFolder}"
      }
    }
  ]
}
```

Если отладчик не подключается:

1. Проверь `php --ri xdebug` в том же контейнере и убедись, что расширение загружено.
2. Проверь `xdebug.mode`, `xdebug.start_with_request`, `xdebug.client_host` и `xdebug.client_port`.
3. Включи `xdebug.log_level=3` и посмотри журнал.
4. Проверь, что IDE запущена в режиме прослушивания порта `9003` и порт не занят другим процессом.
5. Проверь `extra_hosts` и доступность хоста из контейнера: `docker compose exec php php -r 'var_dump(gethostbyname("host.docker.internal"));'`.
6. Убедись, что запрос действительно попадает в контейнер `php`, а не в локальный PHP или другой сервис.

В продакшене Xdebug должен отсутствовать в образе или быть выключен (`xdebug.mode=off`). Проверяй это через `php --ri xdebug` в собранном образе. Не используй один образ с Xdebug для продакшена и разработки.

Для профилирования альтернативой Xdebug может быть SPX; не включай оба расширения одновременно для профилирования. Настройка SPX в контейнере: вынеси `spx.data_dir` в том, задай `spx.http_key` и `spx.http_ip_whitelist`, учитывай адрес шлюза Docker или настрой `spx.http_ip_var` и `spx.http_trusted_proxies` за обратным прокси. Подробнее — в [руководстве по SPX](spx.md).

## Шаг 5. Проверка и диагностика

```sh
# Версии и расширения
docker compose exec php php -v
docker compose exec php php -m
docker compose exec php composer --version

# Настройки PHP-FPM
docker compose exec php php-fpm -tt 2>&1 | head -n 40
docker compose exec php php-fpm -i 2>/dev/null | grep -E 'display_errors|session\.upload_progress|zend\.exception_ignore_args'

# Логи и процессы
docker compose logs -f php nginx
docker compose exec php ps aux
docker compose exec nginx nginx -t

# Проверка ответа и закрытых файлов
curl -i http://localhost:8080/
curl -i http://localhost:8080/.env
curl -i http://localhost:8080/composer.json
```

Если Nginx возвращает `502 Bad Gateway`, проверь:

- слушает ли PHP-FPM порт `9000` внутри контейнера `php`;
- совпадает ли имя сервиса `php` в `fastcgi_pass` с именем в `compose.yaml`;
- находятся ли контейнеры в одной сети;
- совпадает ли `SCRIPT_FILENAME` с путём к файлу внутри контейнера `php`;
- нет ли ошибок в логах `php` и `nginx`.

Если PHP возвращает `500`, проверь логи FPM и приложения, права на `var/`, `storage/`, наличие `vendor/autoload.php` и корректность `SCRIPT_FILENAME`.

## Шаг 6. Безопасность контейнера

- Не запускай контейнер с `--privileged`, не монтируй `/var/run/docker.sock` и не давай приложению лишние возможности ядра.
- Ограничивай ресурсы: `mem_limit`/`deploy.resources.limits`, `cpus`, `pids_limit`, `stop_grace_period`. Это снижает последствия утечек памяти и ошибок в расширениях.
- Для усиления после проверки добавь `read_only: true`, `tmpfs: [/tmp]`, `cap_drop: [ALL]` и отдельные тома для записываемых каталогов. Не применяй `cap_drop: ALL` вслепую: официальному `php-fpm` мастеру могут понадобиться возможности для смены пользователя.
- Не храни секреты в Dockerfile, `ARG`, `ENV` и слоях образа. Используй `docker compose` `secrets`, `env_file` с ограниченными правами или внешний менеджер секретов.
- Проверяй образы на уязвимости (`docker scout cves`, `trivy image` или аналогичное средство) и обновляй базовый образ и расширения.
- Запускай `composer audit --locked` в CI и не допускай установки пакетов с известными уязвимостями.
- Настраивай ротацию логов Docker (`logging.options.max-size`, `max-file`), чтобы логи не заполнили диск.
- Следи за правами на примонтированные каталоги. На Linux UID пользователя хоста может не совпадать с UID `www-data` в контейнере (в Alpine это 82, в Debian — 33). Не используй `chmod 777`; выравнивай UID/GID или используй именованные тома.
- Не публикуй порт PHP-FPM `9000` и порт Xdebug `9003` наружу.
- Для production-образа используй отдельный этап сборки без Xdebug и dev-зависимостей; проверяй `php --ri xdebug` в итоговом образе.

## Чек-лист перед сдачей

- [ ] Базовый образ PHP зафиксирован по версии или digest и соответствует `composer.json`.
- [ ] В продакшен-образе нет Xdebug, dev-зависимостей, компиляторов и секретов; `.dockerignore` исключает `.env`, `.git`, `vendor`, тесты и логи.
- [ ] `composer install --no-dev` выполняется с `composer.lock`; автозагрузка оптимизирована, `composer audit --locked` проходит.
- [ ] PHP-FPM и веб-сервер запущены в разных сервисах; порт `9000` не опубликован на хост.
- [ ] `SCRIPT_FILENAME` в Nginx указывает на путь внутри контейнера PHP; статика отдаётся Nginx, а `.env` и служебные файлы закрыты.
- [ ] Для разработки используется отдельный этап `dev` с Xdebug; `xdebug.client_host` настроен на хост, `discover_client_host=false`, порт `9003` доступен IDE.
- [ ] В продакшене `xdebug.mode=off` или расширение отсутствует; проверено через `php --ri xdebug`.
- [ ] Настроены проверка состояния, `restart`, `no-new-privileges`, лимиты ресурсов и ротация логов.
- [ ] Проверены `docker compose ps`, логи, `curl` к приложению и закрытым файлам; после деплоя перезапущен PHP-FPM при `opcache.validate_timestamps=0`.
