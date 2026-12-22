# Веб-серверы и PHP-FPM: Nginx, Apache2 и Caddy

Руководство по подключению PHP к веб-серверу через PHP-FPM. Общие вопросы настройки самих веб-серверов (TLS, модули, обратный прокси, статика) смотри в навыке `koda-devops`: [Nginx](../../koda-devops/references/nginx.md), [Apache2](../../koda-devops/references/apache.md), [Caddy](../../koda-devops/references/caddy.md). Здесь основное внимание — связке веб-сервера с PHP-FPM и безопасности PHP-рантайма.

## Шаг 1. Проверь окружение и выбери схему

```sh
php -v
php-fpm -v 2>/dev/null || php-fpm8.4 -v 2>/dev/null || true
nginx -v 2>/dev/null || true
apache2 -v 2>/dev/null || httpd -v 2>/dev/null || true
caddy version 2>/dev/null || true
php-fpm -tt 2>&1 | head -n 40
```

Проверь, какой SAPI используется в продакшене:

- **PHP-FPM** — предпочтительный вариант для Nginx, Apache2 и Caddy.
- **Apache `mod_php`** — выполняет PHP внутри процесса веб-сервера. Исторически этот SAPI получает критические уязвимости, затрагивающие именно `mod_php`. Для нового проекта выбирай PHP-FPM; существующий `mod_php` планируй перевести на FPM.
- **`php-cgi`** — устаревший вариант; при его использовании обязателен `cgi.fix_pathinfo = 0`.

Схема с PHP-FPM:

1. Веб-сервер принимает HTTP-запрос и отдаёт статику сам.
2. Запросы к `.php` передаются в PHP-FPM по Unix-сокету или по TCP на локальном интерфейсе.
3. PHP-FPM выполняет скрипт от пользователя пула (`www-data`, `apache` или отдельного пользователя приложения).

Не публикуй порт PHP-FPM `9000` наружу. Для соединения на одной машине используй Unix-сокет; если нужен TCP, слушай только `127.0.0.1` или адрес внутренней сети и ограничивай доступ межсетевым экраном.

## Шаг 2. Настрой пул PHP-FPM

Найди активный пул:

```sh
php-fpm -tt 2>&1 | grep -E 'listen|user|group|pm\.'
grep -R '^listen' /etc/php/*/fpm/pool.d/ 2>/dev/null || true
```

Пример пула для Debian/Ubuntu (путь к сокету и версию PHP подставь свои):

```ini
; /etc/php/8.4/fpm/pool.d/www.conf
[www]
user = www-data
group = www-data

listen = /run/php/php8.4-fpm.sock
listen.owner = www-data
listen.group = www-data
listen.mode = 0660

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

Пояснения:

- `pm.max_children` рассчитывай по памяти: число процессов × средний RSS не должно превышать доступную память. Не ставь слишком большое значение «на всякий случай».
- `pm.max_requests` ограничивает число запросов на процесс и помогает пережить утечки памяти в расширениях.
- `security.limit_extensions = .php` запрещает выполнение файлов с другими расширениями как PHP.
- `catch_workers_output = no` отключает перенаправление вывода воркеров в лог FPM; ошибки должны идти в настроенный `error_log`.
- `request_terminate_timeout` должен быть согласован с таймаутами веб-сервера и приложения.
- Директивы `expose_php`, `cgi.fix_pathinfo`, `session.*` и `opcache.*` задавай в `php.ini` или там, где директива это допускает. Например, `expose_php` можно задать только в `php.ini`. Базовый профиль `php.ini` — в [руководстве по PHP](php.md), раздел «Шаг 4. Базовые настройки `php.ini` для продакшена».
- `process.dumpable = yes` добавляй только при необходимости метрик SPX `/proc/self`; подробности — в [руководстве по SPX](spx.md).

Для TCP-сокета:

```ini
listen = 127.0.0.1:9000
listen.allowed_clients = 127.0.0.1
```

Проверь конфигурацию после правки:

```sh
php-fpm -tt
systemctl reload php8.4-fpm
```

Имя сервиса зависит от дистрибутива и версии: `php8.4-fpm`, `php-fpm` или `php-fpm.service`.

## Шаг 3. Nginx

Проверь синтаксис и итоговую конфигурацию:

```sh
nginx -t
nginx -T 2>/dev/null | grep -n -A20 'server_name'
```

Пример серверного блока для приложения с фронт-контроллером в `public/index.php`. Готовый файл — [`assets/nginx-php.conf`](../assets/nginx-php.conf):

```nginx
server {
    listen 80;
    server_name example.com;
    root /var/www/app/public;
    index index.php;

    client_max_body_size 16m;

    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ ^(.+\.php)(/.*)?$ {
        fastcgi_split_path_info ^(.+\.php)(/.*)$;
        try_files $fastcgi_script_name =404;

        fastcgi_pass unix:/run/php/php8.4-fpm.sock;
        include fastcgi_params;

        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_param PATH_INFO $fastcgi_path_info;
        fastcgi_param HTTP_PROXY "";

        fastcgi_hide_header X-Powered-By;
        fastcgi_connect_timeout 5s;
        fastcgi_send_timeout 60s;
        fastcgi_read_timeout 60s;
    }

    location ~ /\.(?!well-known) {
        deny all;
    }

    location ~* \.(env|git|bak|sql|log|ini|conf|ya?ml)$ {
        deny all;
    }

    location ~* ^/(composer\.(json|lock)|vendor/|node_modules/) {
        deny all;
    }
}
```

Правила и подводные камни:

- `try_files $fastcgi_script_name =404;` не даёт выполнить несуществующий `.php` и защищает от атак с `PATH_INFO`.
- `fastcgi_param SCRIPT_FILENAME` задавай явно после `include fastcgi_params`: в разных дистрибутивах содержимое `fastcgi_params` и `fastcgi.conf` отличается.
- `fastcgi_param HTTP_PROXY "";` закрывает атаку HTTPoxy: заголовок `Proxy` от клиента не должен попадать в переменную `HTTP_PROXY` PHP-процесса.
- `fastcgi_keep_conn` по умолчанию выключен. Включай его только после нагрузочного теста: переиспользование соединений может давать неожиданный эффект при ошибках и перезапусках FPM.
- Если приложение не использует фронт-контроллер, не подставляй `index.php` для всех несуществующих путей: отдавай `=404`.
- Не отдавай из веб-корня `.env`, `.git`, `composer.json`, `composer.lock`, `vendor/`, резервные копии и конфигурационные файлы. Если корень приложения уже `public/`, эти файлы обычно лежат выше и недоступны, но проверь фактическую раскладку.
- `add_header` в `location` перекрывает заголовки уровня `server`; не дублируй их вслепую. Подробности — в [руководстве по Nginx](../../koda-devops/references/nginx.md).
- Для HTTPS добавь `listen 443 ssl`, сертификаты и HSTS на уровне `server`; проверь версию Nginx и синтаксис HTTP/2.

После правки:

```sh
nginx -t && systemctl reload nginx
```

## Шаг 4. Apache2

Для PHP-FPM нужны модули `proxy` и `proxy_fcgi`. На Debian/Ubuntu:

```sh
a2enmod proxy proxy_fcgi setenvif headers rewrite
a2dismod php8.4 2>/dev/null || true
apache2ctl configtest
systemctl restart apache2
```

На RHEL-совместимых системах модули подключаются через `LoadModule` или конфигурацию в `conf.modules.d`; проверь `httpd -M | grep -E 'proxy_fcgi|headers'`.

Пример виртуального хоста. Готовый файл — [`assets/apache-php.conf`](../assets/apache-php.conf):

```apache
<VirtualHost *:80>
    ServerName example.com
    DocumentRoot /var/www/app/public
    DirectoryIndex index.php index.html

    <Directory /var/www/app/public>
        Options -Indexes +FollowSymLinks
        AllowOverride None
        Require all granted
        FallbackResource /index.php
    </Directory>

    <FilesMatch \.php$>
        SetHandler "proxy:unix:/run/php/php8.4-fpm.sock|fcgi://localhost"
    </FilesMatch>

    <FilesMatch "^\.(?!well-known)">
        Require all denied
    </FilesMatch>

    <FilesMatch "\.(env|bak|sql|log|ini|conf|ya?ml)$">
        Require all denied
    </FilesMatch>

    RequestHeader unset Proxy early
    Header always set X-Content-Type-Options "nosniff"
    Header always set Referrer-Policy "strict-origin-when-cross-origin"
    Header unset X-Powered-By
</VirtualHost>
```

Пояснения:

- `SetHandler "proxy:unix:/run/php/php8.4-fpm.sock|fcgi://localhost"` передаёт `.php` в PHP-FPM через Unix-сокет. Путь к сокету должен совпадать с `listen` в пуле FPM.
- `FallbackResource /index.php` удобен для фронт-контроллера. Если приложение не использует единый `index.php`, убери директиву и настрой `RewriteRule` или `ErrorDocument` под свою маршрутизацию.
- `RequestHeader unset Proxy early` защищает от HTTPoxy, как и `fastcgi_param HTTP_PROXY ""` в Nginx.
- Для `PATH_INFO` одного `SetHandler` может быть недостаточно. Используй `ProxyPassMatch` с проверкой `SCRIPT_FILENAME` и логов FPM; не копируй шаблон вслепую, а проверь, что FPM получает путь к существующему скрипту.
- `AllowOverride None` предпочтительнее `All`: правила переноси в конфигурацию `VirtualHost`, `.htaccess` не читается на каждом запросе.
- `Options -Indexes` отключает листинг каталогов. Не включай `MultiViews` без необходимости.
- `mod_php` не используй для нового проекта. Если он уже включён, проверь, что `php_admin_flag`/`php_admin_value` в конфигурации Apache не конфликтуют с настройками PHP-FPM, и планируй миграцию.

После правки:

```sh
apache2ctl configtest && systemctl reload apache2
apache2ctl -S
```

## Шаг 5. Caddy

Caddy сам получает сертификаты для публичных доменов и перенаправляет HTTP на HTTPS. Директива `php_fastcgi` сама добавляет правила `try_files`, разбирает `PATH_INFO` и не передаёт заголовок `Proxy` как `HTTP_PROXY`.

Пример `Caddyfile`. Готовый файл — [`assets/Caddyfile`](../assets/Caddyfile):

```caddyfile
example.com {
    root * /var/www/app/public
    encode zstd gzip

    php_fastcgi unix//run/php/php8.4-fpm.sock {
        dial_timeout 5s
        read_timeout 60s
        write_timeout 60s
    }

    file_server

    header {
        X-Content-Type-Options nosniff
        Referrer-Policy strict-origin-when-cross-origin
        -Server
        -X-Powered-By
    }

    request_body {
        max_size 16MB
    }

    @dotfiles {
        path */.*
        not path /.well-known/*
    }
    respond @dotfiles 404
}
```

Пояснения:

- `unix//run/php/php8.4-fpm.sock` — адрес Unix-сокета; первая часть `unix/` — схема, дальше идёт абсолютный путь с ведущим `/`.
- `php_fastcgi` ожидает, что `index.php` в корне сайта является фронт-контроллером. Если это не так, настрой `try_files` или используй развёрнутую форму `route` из документации Caddy.
- `file_server` отдаёт статику; не включай `browse` в продакшене.
- Не закрывай `/.well-known/` вместе со скрытыми файлами: там могут размещаться проверки ACME для выпуска сертификатов.
- Для локального стенда без публичного домена используй `tls internal` и доверяй локальному CA только там, где это нужно.
- Проверь конфигурацию:

```sh
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
caddy fmt --diff /etc/caddy/Caddyfile
systemctl reload caddy
```

Общие вопросы Caddy, автоматического HTTPS и обратного прокси — в [руководстве по Caddy](../../koda-devops/references/caddy.md). Для FrankenPHP (PHP внутри Caddy) смотри [руководство по FrankenPHP](frankenphp.md). Серверы приложений Swoole и RoadRunner разобраны в [руководстве по Swoole](swoole.md) и [руководстве по RoadRunner](roadrunner.md).

## Шаг 6. Проверка и диагностика

Проверь, что PHP действительно выполняется через FPM, а не через `mod_php` или встроенный сервер:

```sh
curl -i http://example.com/
curl -i http://example.com/index.php
curl -i http://example.com/.env
curl -i http://example.com/composer.json
```

Ожидаемо:

- PHP-страница отдаёт корректный ответ и не раскрывает версию PHP в `X-Powered-By`;
- `.env` и `composer.json` возвращают `403` или `404`, а не содержимое файла;
- запрос к несуществующему `.php` возвращает `404`, а не запускает другой скрипт;
- в заголовках нет `Server` с версией (если это настроено) и `X-Powered-By`.

Полезные команды:

```sh
# Какой SAPI и какие настройки применились
php-fpm -i 2>/dev/null | grep -E 'Server API|display_errors|expose_php|session\.upload_progress|zend\.exception_ignore_args'
php -i | grep -E 'Loaded Configuration File|Scan this dir'

# Слушает ли FPM сокет или порт
ss -ltnp | grep -E ':9000\b' || true
ls -l /run/php/

# Логи
journalctl -u php8.4-fpm -n 100 --no-pager
tail -n 100 /var/log/nginx/error.log 2>/dev/null || true
tail -n 100 /var/log/apache2/error.log 2>/dev/null || true
journalctl -u caddy -n 100 --no-pager 2>/dev/null || true
```

Если страница отдаётся как текст или скачивается, проверь:

- передаётся ли запрос в FPM (`fastcgi_pass`, `SetHandler`, `php_fastcgi`);
- совпадает ли `SCRIPT_FILENAME` с реальным путём внутри файловой системы;
- доступен ли сокет пользователю веб-сервера и группе;
- не перехватывает ли запрос другой `location` или `Alias`;
- не включён ли `cgi.fix_pathinfo = 1` при использовании `php-cgi`.

## Шаг 7. Безопасность

- Не публикуй PHP-FPM `9000` в интернет и не используй `listen = 0.0.0.0:9000` без крайней необходимости.
- Ограничь методы и размер тела запроса на веб-сервере; согласуй `client_max_body_size`, `LimitRequestBody` и `request_body max_size` с лимитами PHP (`upload_max_filesize`, `post_max_size`).
- Отключи `display_errors` и `expose_php` в продакшене; ошибки пиши в лог, а не в ответ.
- Проверь, что `session.upload_progress.enabled = 0`, `session.use_strict_mode = 1`, `session.cookie_httponly = 1`, `session.cookie_secure = 1` и `session.cookie_samesite = Lax` или `Strict`.
- Не отдавай `.env`, `.git`, `composer.json`, `composer.lock`, `vendor/`, логи, дампы и резервные копии. Проверь это запросами, а не только конфигурацией.
- Ограничь доступ к `phpinfo()`, панелям администратора и отладочным маршрутам.
- Обновляй PHP, FPM, веб-сервер и расширения; после обновления перезапускай все воркеры.
- Для TLS используй актуальные протоколы и заголовки безопасности; подробности — в руководствах `koda-devops`.
- Настрой логирование ошибок PHP и веб-сервера без секретов и персональных данных; не включай `zend.exception_ignore_args = 0` в продакшене.

## Чек-лист перед сдачей

- [ ] В продакшене используется PHP-FPM, а не `mod_php`; порт или сокет FPM недоступен извне.
- [ ] Пул FPM настроен: пользователь, сокет, `pm.max_children`, `pm.max_requests`, `security.limit_extensions = .php`.
- [ ] `expose_php = 0` и `display_errors = 0` заданы в `php.ini`/пуле в пределах допустимого; `cgi.fix_pathinfo = 0` при необходимости.
- [ ] Nginx/Apache2/Caddy передают только существующие `.php`-скрипты, `SCRIPT_FILENAME` указывает на реальный файл.
- [ ] Закрыты `.env`, `.git`, `composer.json`, `vendor/`, резервные копии и листинг каталогов.
- [ ] Заголовок `Proxy` не попадает в `HTTP_PROXY` PHP (HTTPoxy); `X-Powered-By` скрыт.
- [ ] `nginx -t`, `apache2ctl configtest` или `caddy validate` проходят без ошибок; после reload проверены ответы `curl`.
- [ ] Версии PHP, веб-сервера и расширений сверены с актуальными бюллетенями; воркеры перезапущены после обновления.
