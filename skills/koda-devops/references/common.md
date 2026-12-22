# Общие проверки инфраструктуры

Руководство по сквозным задачам: определение версий, DNS и сертификаты, проверка портов и сети, заголовки безопасности, логи и мониторинг, резервное копирование конфигураций, принцип наименьших привилегий и разбор типовых ошибок. Оно дополняет руководства по [Kubernetes](kubernetes.md), [Docker Compose](docker-compose.md), [Nginx](nginx.md), [Caddy](caddy.md) и [Apache2](apache.md).

## Шаг 1. Определи версии и сверяй уязвимости

Не фиксируй версии и списки CVE в планах и отчётах. Сначала собери фактические версии, затем сверь их с первоисточниками.

```sh
kubectl version --client 2>/dev/null; kubectl version 2>/dev/null
docker version --format '{{.Client.Version}} / {{.Server.Version}}' 2>/dev/null
docker compose version 2>/dev/null
nginx -v 2>&1; nginx -V 2>&1
caddy version 2>/dev/null
apache2 -v 2>/dev/null || httpd -v 2>/dev/null
openssl version
uname -a
```

| Компонент | Где смотреть актуальные данные |
|---|---|
| Kubernetes | [документация](https://kubernetes.io/docs/), [релизы](https://github.com/kubernetes/kubernetes/releases), [CVE-фид](https://kubernetes.io/docs/reference/issues-security/official-cve-feed/) |
| Docker и Compose | [документация](https://docs.docker.com/), [релизы Engine](https://github.com/moby/moby/releases), [Compose](https://github.com/docker/compose/releases) |
| Nginx | [документация](https://nginx.org/en/docs/), [изменения](https://nginx.org/en/CHANGES), [безопасность](https://nginx.org/en/security_advisories.html) |
| Caddy | [документация](https://caddyserver.com/docs/), [релизы](https://github.com/caddyserver/caddy/releases), GitHub Security Advisories |
| Apache httpd | [документация](https://httpd.apache.org/docs/), [изменения](https://httpd.apache.org/CHANGES_2.4), [безопасность](https://httpd.apache.org/security_report.html) |
| Общие базы | [GitHub Security Advisories](https://github.com/advisories), [NVD](https://nvd.nist.gov/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog), [OSV](https://osv.dev/) |

Правила:
- указывай ветку поддержки и срок её окончания, а не только номер версии;
- для каждой находки фиксируй идентификатор, затронутые версии, условия эксплуатации, исправленную версию и способ проверки;
- если данные источников расходятся, приоритет — бюллетеню поставщика, и отметь это в отчёте;
- после обновления перезапусти или пересобери сервис: обновлённый пакет или манифест сами по себе не меняют работающий процесс или образ.

## Шаг 2. DNS

```sh
dig +short A example.com
dig +short AAAA example.com
dig +short CNAME www.example.com
dig example.com NS +short
dig example.com MX +short
dig example.com TXT +short
dig example.com CAA +short
dig @1.1.1.1 example.com A
dig +trace example.com
getent hosts example.com
```

- Проверяй A и AAAA: если у сервера нет IPv6, а AAAA-запись есть, часть клиентов будет получать ошибки подключения. Аналогично проверяй обратные записи, если они важны.
- Сверяй TTL и распространение после изменения: старые записи могут жить в кэше резолверов до истечения TTL. Для переключения заранее снижай TTL.
- `CAA`-запись ограничивает, какие CA могут выпускать сертификаты; проверь её перед выпуском Let's Encrypt.
- Для проверки локального резолвера используй `dig @<resolver>`, для системы — `getent hosts` (учитывает `/etc/hosts` и NSS).
- Если домен за прокси/CDN, учитывай, что публичный IP отличается от IP сервера, а проверка HTTP-01 может идти через CDN.

## Шаг 3. Сертификаты и TLS

```sh
openssl s_client -connect example.com:443 -servername example.com -showcerts </dev/null
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null \
  | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
curl -vI https://example.com/
curl -v --resolve example.com:443:203.0.113.10 https://example.com/
```

- `-servername` обязателен для проверки виртуального хоста по SNI; без него сервер может отдать другой сертификат.
- Сверяй срок действия, SAN (домены), издателя и цепочку. Промежуточные сертификаты должны отдаваться сервером (обычно `fullchain.pem`).
- Совпадение ключа и сертификата:

```sh
openssl x509 -in cert.pem -noout -pubkey | openssl pkey -pubin -outform der | sha256sum
openssl pkey -in privkey.pem -pubout -outform der | sha256sum
```

- Для самоподписанных сертификатов во внутренней сети распространяй корневой CA через доверенное хранилище, а не отключай проверку (`-k`, `insecure_skip_verify`, `NODE_TLS_REJECT_UNAUTHORIZED=0`) в продакшене.
- Автоматическое продление проверяй принудительным прогоном: `certbot renew --dry-run` для Nginx/Apache, логи ACME и `caddy validate` для Caddy. Следи за сроком действия мониторингом.
- Храни приватные ключи с правами `600` у root/сервисного пользователя, не копируй их в Git и не отдавай по HTTP.

## Шаг 4. Порты, сеть и фаервол

```sh
ss -ltnp
ss -lunp
ss -tanp state established
ss -s
lsof -i :443
nc -vz example.com 443
curl -v --connect-timeout 5 --max-time 15 http://127.0.0.1:8080/health
ip -br addr
ip route
ip -6 route
```

- `ss -ltnp` показывает, кто слушает TCP-порт и на каком адресе; `127.0.0.1:8080` недоступен снаружи, `0.0.0.0:8080` и `[::]:8080` — доступны. Проверяй, что сервис слушает нужный интерфейс.
- `nc -vz` проверяет TCP-соединение; для HTTP используй `curl -v`, для TLS — `openssl s_client`. Не делай выводов о доступности только по `ping`: ICMP часто закрыт.
- Фаервол: `ufw status verbose` (Ubuntu), `nft list ruleset`, `iptables -S`, `firewall-cmd --list-all` (RHEL). В облаках дополнительно проверяй группы безопасности/security groups и сетевые ACL.
- IPv6: если сервис слушает только IPv4, а DNS отдаёт AAAA, подключения по IPv6 будут падать. Проверь `listen [::]:...` и правила фаервола для IPv6.
- В контейнерах и Kubernetes проверяй отдельно: `docker port <container>`, `kubectl get svc,endpointslices -n <ns>`, `kubectl port-forward`, временный под с `curl`/`nc`. Помни, что `localhost` внутри контейнера — это сам контейнер, а не хост.
- SELinux/AppArmor могут блокировать сеть и файлы при формально верной конфигурации: `getenforce`, `ausearch -m avc -ts recent`, `aa-status`, `journalctl -k | grep -i denied`.

## Шаг 5. Заголовки безопасности и проверка ответа

```sh
curl -sI https://example.com/ | sed -n '1,30p'
curl -s -o /dev/null -w '%{http_code} %{time_total} %{remote_ip}\n' https://example.com/
```

Проверяй:
- `Strict-Transport-Security` — только на HTTPS; `max-age` увеличивай постепенно, `includeSubDomains`/`preload` включай осознанно;
- `X-Content-Type-Options: nosniff`;
- `Referrer-Policy` (например, `strict-origin-when-cross-origin`);
- `Content-Security-Policy` — под конкретное приложение, без `unsafe-inline` по умолчанию;
- `X-Frame-Options: DENY` или `SAMEORIGIN` либо `frame-ancestors` в CSP;
- `Permissions-Policy` — отключай неиспользуемые API;
- отсутствие лишних заголовков вроде `Server: nginx/1.x`, `X-Powered-By`, версии фреймворка;
- отсутствие редиректов по кругу и корректный `Location` при HTTP→HTTPS.

Помни про перекрытие заголовков: в Nginx `add_header` в `location` сбрасывает унаследованные заголовки, в Apache проверь, что `Header always set` не перекрыт другими правилами, в Caddy используй один блок `header`.

## Шаг 6. Логи и мониторинг

- Единый формат логов и корреляция: access-логи с `$request_time`/`$upstream_response_time` (Nginx), JSON-логи Caddy, `%D`/`%T` в Apache, логи приложений с request id.
- Просмотр журналов:

```sh
journalctl -u nginx --since "1 hour ago" --no-pager
journalctl -u caddy -f
journalctl -u apache2 --since "today" --no-pager
tail -f /var/log/nginx/error.log
```

- Ротация: проверяй `/etc/logrotate.d/`, не допускай роста логов до заполнения диска; для Nginx после ротации нужен `nginx -s reopen` или `USR1`. Проверяй конфигурацию `logrotate -d /etc/logrotate.d/<file>` (режим отладки, без изменения файлов).
- Время: `timedatectl`, `chronyc tracking`. Рассинхрон часов ломает TLS, ACME, JWT и корреляцию логов.
- Метрики и алерты: доступность (HTTP-проба), срок сертификата, ошибки 5xx, latency, заполнение диска, память/CPU, число перезапусков контейнеров и подов, состояние healthcheck. Для Nginx — `stub_status`, для Caddy — метрики по документации, для хоста — `node_exporter` или аналоги.
- Не публикуй метрики, `/server-status`, `/stub_status` и админ-API в открытую сеть; закрывай их аутентификацией или локальным доступом.

## Шаг 7. Резервное копирование конфигураций

- Храни конфигурации в Git (инфраструктура как код): `compose.yaml`, манифесты Kubernetes, Helm-чарты, `nginx.conf` и сайты, `Caddyfile`, конфиги Apache, systemd-юниты, правила фаервола. Секреты — отдельно, в защищённом хранилище, не в репозитории.
- Регулярно сохраняй то, что не живёт в Git: `/etc/letsencrypt` (сертификаты и ключи ACME), хранилище Caddy с сертификатами, ключи SSH, конфигурации баз данных, сертификаты внутренних CA.
- Для копий используй проверенные средства (`restic`, `borg`, `rsync` в защищённое хранилище), шифруй копии и ограничивай доступ. Проверяй восстановление, а не только создание копий; методику и учения смотри в навыке `backup-restore-drill`.
- Перед изменениями фиксируй текущее состояние: `nginx -T > backup/nginx-$(date +%F).conf`, `apache2ctl -S`, `docker compose config`, `kubectl get ... -o yaml` (без секретов) — чтобы был откат.
- После восстановления проверяй права на ключи, владельцев файлов и валидность конфигурации (`nginx -t`, `caddy validate`, `apachectl configtest`, `docker compose config --quiet`).

## Шаг 8. Принцип наименьших привилегий

- Каждый сервис работает под отдельным непривилегированным пользователем; не запускай веб-серверы, приложения и базы данных от root.
- Файлы конфигурации и ключи — минимальные права (`600`/`640`), каталоги без права записи для посторонних; загрузки и кэш — в отдельные каталоги с ограниченными правами.
- В systemd ограничивай сервис:

```ini
[Service]
User=app
Group=app
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ProtectKernelTunables=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
ReadWritePaths=/var/lib/app
CapabilityBoundingSet=
AmbientCapabilities=
```

Проверяй оценку изоляции через `systemd-analyze security <unit>` и не отключай защиту без причины. Для привязки к портам 80/443 используй `CAP_NET_BIND_SERVICE`, а не запуск от root.
- SSH: `PermitRootLogin no`, вход по ключам, ограничение пользователей (`AllowUsers`), `sshd -t` перед перезагрузкой, `sshd -T` для проверки действующих настроек; для публичных сервисов — `fail2ban` или аналог.
- Фаервол по умолчанию закрыт: открывай только необходимые порты и источники. В Kubernetes — RBAC по минимуму, `automountServiceAccountToken: false`, NetworkPolicy.
- Не давай контейнерам `privileged`, не монтируй `docker.sock` и чувствительные каталоги хоста; в Docker Compose — `read_only`, `cap_drop`, `no-new-privileges`.
- Минимизируй установленные пакеты и модули: меньше компонентов — меньше поверхности атаки и меньше обновлений.

## Шаг 9. Типовые ошибки и как их искать

| Ошибка | Где искать | Что проверить |
|---|---|---|
| Сайт недоступен, но сервис запущен | `ss -ltnp`, `curl -v`, фаервол, DNS | адрес прослушивания (`127.0.0.1` vs `0.0.0.0`), группы безопасности, AAAA, правила фаервола |
| 502 Bad Gateway | `error.log`, логи прокси | upstream запущен, верный порт/путь, права на сокет, SELinux, таймауты |
| 504 Gateway Timeout | `error.log`, метрики upstream | медленный backend, `proxy_read_timeout`, блокировки БД, нагрузка |
| 413 Request Entity Too Large | `error.log` | `client_max_body_size`, `LimitRequestBody`, лимит тела в Caddy/приложении |
| 403/404 на статике | `error.log`, права файлов | `root`/`alias`, `try_files`, `DocumentRoot`, права, скрытые файлы |
| Сертификат не выпускается | логи ACME, `dig`, `curl http://.../.well-known/...` | DNS, порты 80/443, CAA, лимиты CA, редиректы, CDN |
| Ошибка TLS «certificate mismatch» | `openssl s_client -servername` | SNI, SAN, сертификат по умолчанию, промежуточная цепочка |
| Изменения не применяются | вывод `-t`/`validate`, статус сервиса | правка не того файла, нет `include`, сервис не перезапущен, кэш |
| Порт уже занят | `ss -ltnp`, `lsof -i` | старый процесс, systemd-сокет, другой сервис |
| Диск заполнен | `df -h`, `du -sh` | логи без ротации, кэш, образы Docker, временные файлы, `ephemeral-storage` |
| Под в Kubernetes не стартует | `describe`, `logs --previous`, события | см. таблицу в [kubernetes.md](kubernetes.md) |
| Контейнер перезапускается | `docker compose logs`, `inspect` | код выхода, OOM (137), healthcheck, права, секреты |
| Ошибка «too many open files» | `ulimit -n`, `/proc/<pid>/limits` | лимиты дескрипторов, утечки соединений, `nofile` в systemd/Compose |
| Запросы идут не на тот хост | `apache2ctl -S`, `nginx -T`, `caddy adapt` | порядок виртуальных хостов, `server_name`, SNI, `Host` за прокси |
| Редирект по кругу | `curl -vIL`, заголовки | `X-Forwarded-Proto`, схема за прокси, приложение доверяет прокси |
| Не работают WebSocket | DevTools/`curl`, логи | `Upgrade`/`Connection`, `proxy_http_version 1.1`, таймауты, `mod_proxy_wstunnel` |
| Утечка памяти/падения OOM | `dmesg`, `journalctl -k`, метрики | лимиты памяти, утечки приложения, размер буферов и кэшей |

Порядок разбора: сначала факт (что именно не работает и с какого места), затем версии и конфигурация, затем сеть (DNS, порты, фаервол), затем журналы и метрики, затем изменение с проверкой и откатом.

## Чек-лист перед сдачей

- [ ] Собраны фактические версии компонентов и сверены с официальными источниками; уязвимости проверены по бюллетеням.
- [ ] Проверены DNS, сертификаты, порты, фаервол и заголовки безопасности.
- [ ] Логи пишутся с ротацией, настроены базовые метрики и оповещения о доступности и сроке сертификата.
- [ ] Конфигурации хранятся в Git или резервных копиях, восстановление проверено.
- [ ] Сервисы работают с минимальными правами, лишние порты и функции закрыты.
- [ ] В отчёте указаны выполненные команды, изменения, найденные ошибки и то, что проверить не удалось.
