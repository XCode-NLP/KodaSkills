# Nginx как веб-сервер и обратный прокси

Руководство по конфигурации, TLS, производительности, диагностике и безопасности Nginx. Директивы и поведение сверяй с [документацией Nginx](https://nginx.org/en/docs/); конкретные версии и уязвимости не бери из навыка, проверяй их по [релизам](https://nginx.org/en/CHANGES) и бюллетеням.

## Шаг 1. Определи версию, модули и структуру конфигурации

```sh
nginx -v
nginx -V 2>&1 | tr ' ' '\n' | sort
nginx -t
nginx -T 2>/dev/null | head -n 40
systemctl status nginx
ss -ltnp | grep -E ':(80|443)\b'
```

- `nginx -v` — версия, `nginx -V` — версия и сборочные параметры (модули, пути, `--with-http_v2_module`, `--with-http_v3_module`, `--with-stream`).
- `nginx -t` проверяет синтаксис и доступность файлов; `nginx -T` выводит итоговую конфигурацию после всех `include` — удобно для проверки, что именно применилось.
- Основной файл: `/etc/nginx/nginx.conf`, сайты — `/etc/nginx/conf.d/*.conf` или `/etc/nginx/sites-enabled/*` (Debian/Ubuntu). Найди активные `include` и не правь неиспользуемые файлы.
- Перезагрузка без разрыва соединений: `nginx -s reload` или `systemctl reload nginx`. Перед перезагрузкой всегда `nginx -t`.

## Шаг 2. Базовые блоки конфигурации

```nginx
worker_processes auto;

events {
    worker_connections 1024;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;
    sendfile      on;
    tcp_nopush    on;
    keepalive_timeout 65;
    server_tokens off;

    map $http_upgrade $connection_upgrade {
        default upgrade;
        ''      close;
    }

    upstream api_backend {
        server 127.0.0.1:8080 max_fails=3 fail_timeout=10s;
        server 127.0.0.1:8081 backup;
        keepalive 32;
    }

    server {
        listen 80;
        listen [::]:80;
        server_name example.com www.example.com;
        return 301 https://$host$request_uri;
    }

    server {
        listen 443 ssl;
        listen [::]:443 ssl;
        http2 on;
        server_name example.com www.example.com;

        ssl_certificate     /etc/letsencrypt/live/example.com/fullchain.pem;
        ssl_certificate_key /etc/letsencrypt/live/example.com/privkey.pem;
        ssl_protocols       TLSv1.2 TLSv1.3;
        ssl_session_cache   shared:SSL:10m;
        ssl_session_timeout 1d;
        ssl_prefer_server_ciphers off;

        add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
        add_header X-Content-Type-Options "nosniff" always;
        add_header Referrer-Policy "strict-origin-when-cross-origin" always;

        location / {
            proxy_pass http://api_backend;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_connect_timeout 5s;
            proxy_send_timeout 60s;
            proxy_read_timeout 60s;
        }
    }
}
```

Примечания:
- `listen 443 ssl; http2 on;` — современная форма для Nginx 1.25.1+; в старых версиях HTTP/2 включается параметром `listen 443 ssl http2;`. Проверь версию и модуль `http_v2_module`.
- `proxy_pass` с URI в конце (`proxy_pass http://backend/;`) заменяет совпавшую часть `location` на указанный URI; без URI путь передаётся как есть. Не путай эти формы.
- `upstream` с `keepalive` требует `proxy_http_version 1.1` и сброса `Connection` (для WebSocket используется `map` выше, для обычных запросов `proxy_set_header Connection "";`).
- Не наследуй `add_header` вслепую: директива в `location` перекрывает все `add_header` уровня `server`, поэтому при добавлении заголовков в `location` повтори общие или используй `include` с общим файлом.

## Шаг 3. Статика и `try_files`

```nginx
server {
    listen 80;
    server_name static.example.com;
    root /var/www/site;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }

    location /assets/ {
        expires 30d;
        add_header Cache-Control "public, immutable";
    }

    location ~ /\.(?!well-known) {
        deny all;
    }

    location ~* \.(?:env|git|bak|sql|ini|log|conf)$ {
        deny all;
    }
}
```

- `root` добавляет путь к корню; `alias` заменяет совпавшую часть `location`. Для `alias` следи за завершающим слэшем и в `location`, и в значении, чтобы избежать обхода путей.
- `try_files $uri $uri/ /index.php?$query_string;` — типовой шаблон для фронтенд-приложений и PHP-фронт-контроллера.
- Отключай листинг каталогов (`autoindex off` — значение по умолчанию) и не публикуй исходники, конфиги, `.git`, `.env`, дампы и резервные копии.

## Шаг 4. Проксирование, заголовки, буферизация и WebSocket

- Заголовки, которые нужны приложению за прокси: `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`, при необходимости `X-Forwarded-Host`, `X-Forwarded-Port`. Если перед Nginx стоит балансировщик, настрой `set_real_ip_from` и `real_ip_header` для реального IP клиента.
- **Буферизация ответа:** `proxy_buffering on` (по умолчанию) копит ответ upstream в буферах (`proxy_buffer_size`, `proxy_buffers`, `proxy_busy_buffers_size`, `proxy_max_temp_file_size`). Для SSE, стриминга и больших файлов отключай (`proxy_buffering off`) или настраивай `X-Accel-Buffering: no` в ответе приложения.
- **Буферизация запроса:** `proxy_request_buffering off` отключает накопление тела запроса на диске — нужно для потоковой загрузки, но увеличивает нагрузку на upstream.
- **Таймауты:** `proxy_connect_timeout`, `proxy_send_timeout`, `proxy_read_timeout`; не ставь их слишком маленькими для медленных приложений и отчётов.
- **WebSocket:** используй `map $http_upgrade $connection_upgrade` из примера выше, `proxy_http_version 1.1`, заголовки `Upgrade` и `Connection`, при необходимости `proxy_read_timeout 3600s`.
- **Размер тела:** `client_max_body_size 10m;` — иначе получишь 413.
- **Ошибки upstream:** `proxy_next_upstream error timeout http_502 http_503 http_504;` (учитывай, что повтор неидемпотентных методов может быть опасен).

## Шаг 5. Кэширование и сжатие

```nginx
http {
    proxy_cache_path /var/cache/nginx levels=1:2 keys_zone=app_cache:20m
                     max_size=1g inactive=60m use_temp_path=off;

    server {
        location /api/public/ {
            proxy_pass http://api_backend;
            proxy_cache app_cache;
            proxy_cache_key "$scheme$proxy_host$request_uri";
            proxy_cache_valid 200 301 302 10m;
            proxy_cache_valid 404 1m;
            proxy_cache_use_stale error timeout updating http_500 http_502 http_503 http_504;
            proxy_cache_lock on;
            proxy_cache_bypass $http_authorization $cookie_nocache;
            add_header X-Cache-Status $upstream_cache_status always;
        }
    }
}
```

- Кэшируй только явно разрешённые ответы; не кэшируй авторизованные и персональные данные. Проверяй заголовки `Cache-Control`, `Vary` и `Set-Cookie` у upstream.
- Сжатие:

```nginx
gzip on;
gzip_vary on;
gzip_min_length 1024;
gzip_comp_level 5;
gzip_types text/plain text/css application/json application/javascript application/xml image/svg+xml;
```

- Brotli и Zstandard не входят в стандартную сборку Nginx; подключаются модулями, проверяй их наличие через `nginx -V` и не добавляй директивы, которых нет в сборке.

## Шаг 6. TLS и Let's Encrypt

1. Убедись, что домен указывает на сервер, порты 80 и 443 открыты, а Nginx отвечает на `/.well-known/acme-challenge/`.
2. Выпуск через Certbot:

```sh
certbot certonly --webroot -w /var/www/certbot -d example.com -d www.example.com
# или автоматическая правка конфигурации (делай на копии/в репозитории)
certbot --nginx -d example.com
certbot renew --dry-run
systemctl list-timers | grep -i certbot
```

3. В конфигурации указывай `fullchain.pem` и `privkey.pem` из `/etc/letsencrypt/live/<domain>/`; после обновления сертификата перезагружай Nginx (`renewal-hooks/deploy/` или `--deploy-hook "systemctl reload nginx"`).
4. Проверяй сертификат:

```sh
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
curl -vI https://example.com/
```

5. **Права:** приватный ключ доступен только root (каталог `live` закрыт), не копируй ключи в репозиторий и не раздавай по HTTP. Для внутренних сервисов используй внутренний CA или mTLS, если он принят.
6. **HTTP/3 (QUIC):** требует модуль `http_v3_module` и UDP-порт 443; включается через `listen 443 quic reuseport;` и `add_header Alt-Svc 'h3=":443"; ma=86400';`. Проверь сборку и открытие UDP в фаерволе, не включай на старых клиентах без теста.

## Шаг 7. Ограничение частоты запросов и доступ

```nginx
http {
    limit_req_zone $binary_remote_addr zone=perip:10m rate=10r/s;
    limit_conn_zone $binary_remote_addr zone=conn_perip:10m;

    server {
        location /login {
            limit_req zone=perip burst=10 nodelay;
            limit_conn conn_perip 20;
            limit_req_status 429;
            proxy_pass http://api_backend;
        }

        location /admin {
            allow 10.0.0.0/8;
            deny all;
            proxy_pass http://api_backend;
        }
    }
}
```

- `limit_req_zone` и `limit_conn_zone` должны находиться в контексте `http`, а `limit_req`/`limit_conn` — в `server` или `location`.
- `burst` и `nodelay` сглаживают всплески; `limit_req_status 429` возвращает корректный код вместо 503.
- Для базовой аутентификации используй `auth_basic` и `auth_basic_user_file` (файл создаётся `htpasswd` из пакета `apache2-utils`/`httpd-tools`), но не полагайся только на неё для чувствительных систем — ставь приложение с полноценной аутентификацией.
- Ограничивай методы: `limit_except GET POST { deny all; }` внутри `location`; не забывай про `OPTIONS`/`HEAD`, если они нужны.
- Для защиты от перебора используй `limit_req` и `fail2ban`, читающий access/error-логи; не блокируй по IP вслепую, если за прокси стоят реальные клиенты.

## Шаг 8. Логирование и диагностика

```nginx
http {
    log_format main '$remote_addr - $remote_user [$time_local] "$request" '
                    '$status $body_bytes_sent "$http_referer" "$http_user_agent" '
                    'rt=$request_time ua="$upstream_addr" us="$upstream_status" '
                    'urt="$upstream_response_time"';
    access_log /var/log/nginx/access.log main;
    error_log  /var/log/nginx/error.log warn;
}
```

- Для диагностики прокси используй `$upstream_addr`, `$upstream_status`, `$upstream_response_time`, `$request_time`, `$status`.
- `error_log` с уровнем `warn` или `error` в продакшене; для разбора включай `info`/`debug` только временно.
- Встроенная статистика: модуль `stub_status` (`location /stub_status { stub_status; allow 127.0.0.1; deny all; }`) — не публикуй наружу.
- Ротация логов — через `logrotate` с сигналом `USR1` или `nginx -s reopen`.

Разбор типовых ошибок:

| Код | Вероятная причина | Что проверить |
|---|---|---|
| 502 Bad Gateway | upstream не запущен, неверный порт/адрес, ошибка соединения, таймаут, SELinux/AppArmor, нет прав на сокет | `error.log`, `ss -ltnp`, `curl -v http://127.0.0.1:<port>/`, `proxy_pass`, `upstream` |
| 504 Gateway Timeout | приложение отвечает дольше `proxy_read_timeout` | `$upstream_response_time`, логи приложения, таймауты, нагрузка |
| 413 Request Entity Too Large | превышен `client_max_body_size` | увеличить лимит или настроить загрузку иначе |
| 499 Client Closed Request | клиент закрыл соединение раньше ответа | медленный backend, таймауты клиента, большие ответы |
| 503 Service Unavailable | `limit_req`/`limit_conn` или все upstream недоступны (`max_fails`) | лимиты, healthcheck upstream, логи |
| 403/404 на статике | права файлов, `root`/`alias`, `try_files`, скрытые файлы | `ls -l`, `nginx -T`, `error_log` |

## Шаг 9. Безопасность

- `server_tokens off;` — скрыть версию Nginx в заголовках и страницах ошибок.
- Заголовки безопасности: `Strict-Transport-Security` (только на HTTPS, начни с небольшого `max-age`), `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `Content-Security-Policy` (осознанно, по приложению), `X-Frame-Options` или `frame-ancestors`. Проверяй наследование `add_header` (см. шаг 2).
- Рабочие процессы не должны работать от root; проверь директиву `user` и права на конфиги/сертификаты/логи. Мастер-процесс запускается от root только для привязки к привилегированным портам.
- Отключи ненужные методы и закрой служебные пути; не публикуй `stub_status`, статус-страницы, метрики и админ-интерфейсы.
- Проверяй конфигурацию на инъекции через переменные: не подставляй пользовательский ввод в `proxy_pass` без строгого белого списка.
- Ограничивай размеры запросов (`client_max_body_size`, `client_body_timeout`, `client_header_timeout`), число соединений и частоту запросов.
- Не используй устаревшие протоколы (SSLv3, TLS 1.0/1.1), слабые шифры и самоподписанные сертификаты в продакшене.
- Обновляй Nginx и модули по бюллетеням; после обновления проверяй `nginx -t` и перезагружай. Для аудита PHP-приложений за Nginx смотри навык `koda-php`.

## Чек-лист перед сдачей

- [ ] `nginx -t` проходит без ошибок и предупреждений.
- [ ] Для сайта настроены редирект HTTP→HTTPS, валидный сертификат, `ssl_protocols TLSv1.2 TLSv1.3` и HSTS (осознанно).
- [ ] Прокси передаёт `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`; WebSocket и буферизация настроены под приложение.
- [ ] Заданы `client_max_body_size`, таймауты, лимиты частоты запросов и логирование с `$upstream_*`.
- [ ] `server_tokens off`, заголовки безопасности не перекрыты в `location`, служебные пути закрыты.
- [ ] Права на ключи и конфиги минимальны, обновление сертификатов автоматизировано и проверено `certbot renew --dry-run`.
