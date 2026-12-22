# Caddy как веб-сервер и обратный прокси

Руководство по `Caddyfile`, автоматическому HTTPS, обратному проксированию, проверке и безопасному сопровождению Caddy. Директивы и флаги сверяй с [документацией Caddy](https://caddyserver.com/docs/), а версии и уязвимости — с [релизами](https://github.com/caddyserver/caddy/releases) и GitHub Security Advisories. Настройку FrankenPHP (PHP внутри Caddy) смотри в руководстве по FrankenPHP навыка `koda-php`.

## Шаг 1. Определи версию, модули и конфигурацию

```sh
caddy version
caddy build-info
caddy list-modules --skip-standard
caddy environ
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
caddy fmt --diff /etc/caddy/Caddyfile
systemctl status caddy
ss -ltnp | grep -E ':(80|443|2019)\b'
```

- `caddy list-modules` показывает, какие модули собраны в бинарник; плагины (DNS-провайдеры, ограничители частоты, метрики) работают только при наличии в сборке.
- `caddy build-info` показывает версии модулей и замены; полезно для проверки, что установлен пропатченный бинарник.
- Конфигурация Caddyfile преобразуется в канонический JSON: `caddy adapt --config Caddyfile --pretty` выводит результат без запуска, `--validate` дополнительно проверяет загрузку модулей и сертификатов.

## Шаг 2. Caddyfile: сайты, обработчики, matchers

```caddyfile
{
    email admin@example.com
    # admin localhost:2019
}

example.com, www.example.com {
    encode zstd gzip

    header {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-Content-Type-Options "nosniff"
        Referrer-Policy "strict-origin-when-cross-origin"
        -Server
    }

    log {
        output file /var/log/caddy/access.log {
            roll_size 50MiB
            roll_keep 5
        }
        format json
    }

    root * /srv/www
    try_files {path} /index.html
    file_server

    handle_path /api/* {
        reverse_proxy api:8080
    }

    handle /healthz {
        respond "ok" 200
    }
}
```

- Адрес сайта задаёт домен и порт: `example.com` автоматически обслуживается по HTTPS с перенаправлением с HTTP; `:80` или `http://example.com` — только HTTP (например, за внешним терминатором TLS).
- `handle` группирует директивы с собственным порядком; `handle_path` дополнительно срезает совпавший префикс пути перед передачей дальше. `route` выполняет директивы строго в указанном порядке. Используй `handle`, когда важно изолировать набор директив, и не смешивай с дублирующими маршрутами.
- **Matchers** задают условия: именованные (`@api { ... }`) и inline (`*`, `/api/*`). Внутри матчера доступны `path`, `path_regexp`, `method`, `host`, `header`, `remote_ip`, `query`, `not`, `expression`. Пример:

```caddyfile
@api {
    path /api/*
    method GET POST
    not remote_ip 10.0.0.0/8
}

reverse_proxy @api api:8080
```

- `reverse_proxy` поддерживает `to`, `lb_policy`, `lb_retries`, `lb_try_duration`, `health_uri`, `health_interval`, `fail_duration`, `max_fails`, `header_up`, `header_down`, `flush_interval` (для SSE/стриминга), `transport http { ... }`. По умолчанию соединение с upstream идёт по HTTP; `https://` в адресе включает TLS к upstream. Не используй `tls_insecure_skip_verify` в продакшене.
- Для WebSocket отдельная настройка не нужна: `reverse_proxy` проксирует обновление протокола, при необходимости задай `flush_interval -1` для потоковых ответов.
- `trusted_proxies` (глобальная опция или в `reverse_proxy`) указывает, чьим `X-Forwarded-*` доверять, если перед Caddy стоит балансировщик. Не доверяй заголовкам от недоверенных адресов.
- `file_server` отдаёт статику из `root`; не включай `browse` в продакшене. `encode zstd gzip` сжимает ответы, если клиент поддерживает.
- `tls` задаёт почту ACME, собственные сертификаты, `internal` CA или параметры протоколов:

```caddyfile
example.com {
    tls admin@example.com {
        protocols tls1.2 tls1.3
    }
    reverse_proxy api:8080
}
```

Значения по умолчанию у Caddy безопасные (TLS 1.2–1.3, современные шифры); меняй их только при наличии причины.

## Шаг 3. Автоматический HTTPS

- Для публичных доменов Caddy сам получает и продлевает сертификаты через ACME (Let's Encrypt и резервный ZeroSSL), выполняет HTTP-01 или TLS-ALPN-01 проверку и перенаправляет HTTP на HTTPS. Нужны DNS-запись на сервер и доступность портов 80 и 443.
- Для DNS-01 (дикие домены, закрытый 80 порт, внутренние зоны) нужен плагин DNS-провайдера:

```caddyfile
*.example.com {
    tls admin@example.com {
        dns <provider_name> <params...>
    }
    reverse_proxy api:8080
}
```

Синтаксис параметров зависит от плагина — сверяй с его документацией и проверяй наличие модуля через `caddy list-modules`.
- Для внутренних сервисов используй `tls internal` (локальный CA Caddy) и распространяй корневой сертификат `caddy trust` только там, где он нужен.
- Сертификаты и ключи ACME хранятся в каталоге данных Caddy (обычно `/var/lib/caddy/.local/share/caddy` или путь из опции `storage`). Закрой права на каталог и не копируй его в Git; перенос на другой сервер требует копирования и этого хранилища, иначе Caddy выпустит новые сертификаты.
- Проверяй выпуск и продление по логам (`journalctl -u caddy`), `caddy validate` и внешним подключением:

```sh
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null | openssl x509 -noout -subject -issuer -dates
curl -vI https://example.com/
```

## Шаг 4. JSON-конфигурация и админ-API

- Caddyfile — удобный входной формат; внутри Caddy работает с JSON. Если конфигурацию генерирует автоматизация, можно хранить JSON:

```sh
caddy adapt --config /etc/caddy/Caddyfile --pretty > /etc/caddy/caddy.json
caddy validate --config /etc/caddy/caddy.json
caddy run --config /etc/caddy/caddy.json
```

- Админ-API по умолчанию слушает `localhost:2019`; `caddy reload` отправляет конфигурацию через `POST /load`. Если админ-API отключён (`admin off` в глобальных опциях), `caddy reload` работать не будет — для смены конфигурации потребуется перезапуск сервиса.
- Не публикуй админ-API в сеть: через него можно изменить конфигурацию и получить доступ к внутренним обработчикам. Ограничь его `localhost` или отключи, если управление идёт только файлом.

## Шаг 5. Проверка и перезагрузка

```sh
caddy fmt --overwrite /etc/caddy/Caddyfile
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
```

- `caddy fmt` приводит Caddyfile к каноническому виду и возвращает ненулевой код, если были отличия; `--overwrite` записывает результат в файл.
- `caddy validate` проверяет синтаксис и загрузку модулей (сертификаты по файлам могут проверяться при провижининге; ошибки вроде отсутствующего файла сертификата проявятся при запуске/перезагрузке).
- `caddy reload` применяет конфигурацию без разрыва активных соединений, если админ-API доступен. Перед перезагрузкой всегда проверяй `validate`.
- После перезагрузки проверь `systemctl status caddy`, журнал и реальный ответ через `curl -v`.

## Шаг 6. Безопасность и ограничения

- **Заголовки:** задавай `Strict-Transport-Security` (осознанно, только на HTTPS), `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `Content-Security-Policy`; убирай лишние заголовки через `header -Server` и `header -X-Powered-By`.
- **Доступ:** не включай `browse`, закрывай служебные пути (`respond 404` или `abort` для скрытых файлов и `.git`), не проксируй внутренние админ-интерфейсы наружу. Для базовой аутентификации используй `basic_auth` (в старых версиях — `basicauth`) и хэши из `caddy hash-password`, но не полагайся только на неё.
- **Размеры и таймауты:** ограничивай тело запроса (директива `request_body` с `max_size`, в Caddy 2.10+ экспериментальная — проверь версию и документацию), задавай разумные таймауты транспорта (`dial_timeout`, `response_header_timeout`) в `transport http` и общие таймауты обработчиков по документации вашей версии.
- **Ограничение частоты запросов:** в стандартную сборку Caddy оно не входит; используй плагин `caddy-ratelimit` (проверь наличие в `caddy list-modules` и документацию плагина), средства ОС или внешний прокси/балансировщик. Не пиши директивы, которых нет в сборке.
- **Права:** запускай Caddy под отдельным непривилегированным пользователем; для портов 80/443 выдавай только `CAP_NET_BIND_SERVICE` (через systemd или `setcap`) вместо запуска от root. Права на конфиги, логи и хранилище сертификатов — минимальные.
- **Обновления:** обновляй бинарник и плагины, проверяй `caddy build-info` и пересобирай через `xcaddy` при использовании плагинов. Не запускай непроверенные сторонние модули в продакшене.
- **Логи:** включи `log` с ротацией, не пиши в логи секреты и токены; для отладки используй `debug` в глобальных опциях временно, а не постоянно.

## Диагностика

| Симптом | Что проверить |
|---|---|
| Сайт не получает сертификат | DNS-запись, доступность 80/443, порты фаервола, логи ACME (`journalctl -u caddy`), лимиты CA, `caddy validate` |
| 502 Bad Gateway | upstream не запущен или неверный адрес/порт, ошибка TLS к upstream, таймаут; смотри `reverse_proxy` и логи |
| 404 на SPA | `try_files`, `root`, порядок `handle`/`handle_path`, срезание префикса |
| `caddy reload` не работает | админ-API отключён или недоступен, ошибка валидации нового конфига; смотри вывод команды |
| Изменения не применились | проверь, что редактируешь файл из юнита systemd (`--config`), и что перезагрузка прошла успешно |
| Неизвестная директива/модуль | модуль не собран в бинарник; проверь `caddy list-modules` |

## Чек-лист перед сдачей

- [ ] `caddy fmt --diff` не показывает отличий, `caddy validate` проходит.
- [ ] Для публичных доменов работает автоматический HTTPS, HTTP перенаправляется на HTTPS, срок сертификата проверен.
- [ ] Заданы заголовки безопасности, служебные пути закрыты, `browse` выключен.
- [ ] Админ-API не опубликован в сеть; права на хранилище сертификатов и конфиги минимальны.
- [ ] `reverse_proxy` настроен на реальный upstream, при необходимости заданы healthcheck, `trusted_proxies` и ограничение размеров тела.
- [ ] После `caddy reload` проверены статус сервиса, журнал и ответ через `curl -v`.
