---
name: koda-devops
description: "Используй при развёртывании и сопровождении сервисов: Kubernetes и kubectl, манифесты и Helm, Docker Compose, Nginx, Caddy и Apache2 как обратный прокси и веб-сервер, TLS, диагностика сети и конфигураций, безопасность инфраструктуры."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [devops, kubernetes, docker, nginx, безопасность]
---

# DevOps-инфраструктура

Сначала определи, где и что ты сопровождаешь: локальная машина, VPS или кластер. Проверь доступные инструменты и их версии, не полагайся на память:

```sh
kubectl version --client && kubectl config current-context
docker version && docker compose version
nginx -v 2>&1; caddy version 2>&1; apache2 -v 2>&1 || httpd -v 2>&1
```

Актуальные версии, поддерживаемые ветки и уязвимости не бери из навыка: сверяй их с [документацией Kubernetes](https://kubernetes.io/docs/), [документацией Docker](https://docs.docker.com/), [документацией Nginx](https://nginx.org/en/docs/), [документацией Caddy](https://caddyserver.com/docs/) и [документацией Apache httpd](https://httpd.apache.org/docs/), а также с GitHub Security Advisories, NVD и CISA KEV. Загружай только материал по своей задаче.

## Kubernetes

Открой [руководство по Kubernetes](references/kubernetes.md): архитектура, kubectl и контексты, манифесты с requests/limits и пробами, Helm и Kustomize, сеть и хранилище, диагностика подов, RBAC и безопасность, обновления и откаты. Перед применением манифестов проверяй их через `kubectl diff` и `--dry-run`, а изменения в кластере делай осознанно с учётом выбранного контекста.

## Docker Compose

В [руководстве по Docker Compose](references/docker-compose.md) собраны `compose.yaml`, профили, тома, сети, healthcheck, переменные окружения, секреты, ограничения ресурсов, логирование и безопасность контейнеров. Используй команду `docker compose` (не `docker-compose`) и не добавляй устаревший ключ `version:`. Тонкости сборки образов и `Dockerfile` смотри в навыке `docker-pro`.

## Nginx

[Руководство по Nginx](references/nginx.md) покрывает `server` и `location`, `upstream`, `proxy_pass`, заголовки, буферизацию, кэширование, WebSocket, статику, TLS и Let's Encrypt, HTTP/2 и HTTP/3, ограничение частоты запросов, `nginx -t` и разбор ошибок 502/504. Проверяй конфигурацию до перезагрузки.

## Caddy

В [руководстве по Caddy](references/caddy.md) описаны `Caddyfile` и JSON-конфиг, автоматический HTTPS, `reverse_proxy`, `handle` и matchers, команды `caddy validate`, `caddy fmt`, `caddy reload`, безопасность и ограничения. Настройку FrankenPHP смотри в навыке `koda-php` (руководство по FrankenPHP).

## Apache2 и httpd

Открой [руководство по Apache2/httpd](references/apache.md) для виртуальных хостов, модулей `a2enmod`, `.htaccess`, `mod_proxy` и `mod_rewrite`, TLS, `apachectl configtest`, диагностики и безопасности. Учитывай различия дистрибутивов Debian/Ubuntu и RHEL.

## Общие проверки и безопасность

[Общее руководство](references/common.md) содержит проверку DNS и сертификатов, заголовки безопасности, диагностику портов и сети (`ss`, `curl -v`, `openssl s_client`, `dig`), логи и мониторинг, резервное копирование конфигураций, принцип наименьших привилегий и таблицу типовых ошибок. Учитывай принцип наименьших прав для каждого сервиса и пользователя.

## Смежные навыки

Не дублируй их содержание: `virtualization` — виртуальные машины и гипервизоры, `yandex-cloud` — управляемые сервисы Яндекс Облака, `selectel-ops` — чтение ресурсов Selectel, `backup-restore-drill` — резервное копирование и учения, `webhook-reliability` — надёжная доставка webhook, `docker-pro` — Dockerfile и BuildKit, `koda-php` — PHP-рантайм, FrankenPHP, Swoole, RoadRunner и Temporal.

## Проверка результата

Проверь конфигурацию штатными средствами: `kubectl diff` и `--dry-run=server` для манифестов, `docker compose config` для Compose, `nginx -t`, `caddy validate`, `apachectl configtest`. После применения проверь доступность сервиса через `curl -v`, журналы и события, а в отчёте перечисли изменения, выполненные команды и то, что проверить не удалось.
