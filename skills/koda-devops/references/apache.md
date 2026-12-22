# Apache2 и httpd

Руководство по виртуальным хостам, модулям, `.htaccess`, `mod_proxy` и `mod_rewrite`, TLS, проверке конфигурации, диагностике и безопасности Apache HTTP Server. Директивы сверяй с [документацией Apache httpd](https://httpd.apache.org/docs/), версии и уязвимости — с [релизами](https://httpd.apache.org/download.cgi) и бюллетенями безопасности, а также с GitHub Security Advisories и NVD.

## Шаг 1. Определи дистрибутив, версию и раскладку конфигурации

```sh
apache2 -v 2>/dev/null || httpd -v 2>/dev/null
apache2ctl -V 2>/dev/null || httpd -V 2>/dev/null
apache2ctl -M 2>/dev/null || httpd -M 2>/dev/null
apache2ctl -S 2>/dev/null || httpd -S 2>/dev/null
apache2ctl -t 2>/dev/null || httpd -t 2>/dev/null
ss -ltnp | grep -E ':(80|443)\b'
```

Раскладка зависит от дистрибутива:
- **Debian/Ubuntu:** основной файл `/etc/apache2/apache2.conf`, порты в `/etc/apache2/ports.conf`, сайты в `/etc/apache2/sites-available` и `sites-enabled`, модули в `/etc/apache2/mods-available` и `mods-enabled`, фрагменты конфигурации в `conf-available` и `conf-enabled`, логи в `/var/log/apache2/`, пользователь `www-data`.
- **RHEL/Fedora/centOS-совместимые:** `/etc/httpd/conf/httpd.conf`, дополнительные файлы в `/etc/httpd/conf.d/*.conf` и `/etc/httpd/conf.modules.d/*.conf`, логи в `/var/log/httpd/`, пользователь `apache`, бинарник `httpd`, сервис `httpd`.

Команды управления (Debian/Ubuntu): `a2ensite`, `a2dissite`, `a2enmod`, `a2dismod`, `a2enconf`, `a2disconf`, `a2query -m <module>`; на RHEL аналогов `a2*` нет — модули включаются файлами в `conf.modules.d` или директивой `LoadModule` в `httpd.conf`. В RHEL также может быть SELinux (`getenforce`): он влияет на доступ к файлам, прокси и портам.

## Шаг 2. Виртуальные хосты

```apache
<VirtualHost *:80>
    ServerName example.com
    ServerAlias www.example.com
    Redirect permanent / https://example.com/
</VirtualHost>

<VirtualHost *:443>
    ServerName example.com
    ServerAlias www.example.com
    DocumentRoot /var/www/example

    Protocols h2 http/1.1
    SSLEngine on
    SSLCertificateFile    /etc/letsencrypt/live/example.com/fullchain.pem
    SSLCertificateKeyFile /etc/letsencrypt/live/example.com/privkey.pem
    SSLProtocol all -SSLv3 -TLSv1 -TLSv1.1
    SSLHonorCipherOrder off

    Header always set Strict-Transport-Security "max-age=31536000; includeSubDomains"
    Header always set X-Content-Type-Options "nosniff"
    Header always set Referrer-Policy "strict-origin-when-cross-origin"

    <Directory /var/www/example>
        Options -Indexes -MultiViews +FollowSymLinks
        AllowOverride None
        Require all granted
    </Directory>

    ProxyPreserveHost On
    ProxyPass        / http://127.0.0.1:8080/
    ProxyPassReverse / http://127.0.0.1:8080/
    RequestHeader set X-Forwarded-Proto "https"
</VirtualHost>
```

Правила:
- После создания файла в `sites-available` включи сайт (`a2ensite example.conf`) или положи файл в `conf.d` (RHEL), затем проверь `apachectl configtest` и перезагрузи сервис.
- `apache2ctl -S` показывает, какой `VirtualHost` обслуживает `ServerName`/`ServerAlias`; проверяй после каждой правки.
- `DocumentRoot` и `<Directory>` должны соответствовать друг другу; права файлов — минимальные, владелец — пользователь веб-сервера только на записываемые каталоги (загрузки, кэш).
- Не задавай `AllowOverride All` без необходимости: `.htaccess` на каждом запросе ищется по дереву каталогов и замедляет работу. В продакшене предпочитай `AllowOverride None`, а правила переноси в конфигурацию `VirtualHost`.

## Шаг 3. Модули

```sh
a2query -m ssl
a2enmod ssl headers proxy proxy_http rewrite remoteip deflate expires http2
a2dismod autoindex negotiation
apache2ctl configtest
systemctl reload apache2
```

- Типовые модули: `ssl` (TLS), `headers` (заголовки запросов/ответов), `proxy` и `proxy_http` (обратный прокси), `rewrite` (`mod_rewrite`), `remoteip` (реальный IP за прокси), `deflate` (сжатие), `expires` (кэширование), `http2` (HTTP/2), `status` (статистика), `reqtimeout` (таймауты чтения запроса), `security2` (ModSecurity, если установлен).
- После включения/выключения модуля проверь `apache2ctl -M` и `apache2ctl configtest`; отключай неиспользуемые модули (`autoindex`, `negotiation`, `status` на публичных интерфейсах).
- Модуль `http2` доступен в зависимости от сборки и версии; проверь `apache2ctl -M | grep http2` и документацию, прежде чем включать `Protocols h2 http/1.1`.

## Шаг 4. `.htaccess` и `mod_rewrite`

`.htaccess` полезен там, где нет доступа к конфигурации сервера или нужны локальные правила. В продакшене по возможности переноси правила в `VirtualHost` и оставляй `AllowOverride None`.

```apache
# Перенаправление на HTTPS
RewriteEngine On
RewriteCond %{HTTPS} !=on
RewriteRule ^ https://%{HTTP_HOST}%{REQUEST_URI} [L,R=301]

# Фронт-контроллер приложения
RewriteCond %{REQUEST_FILENAME} !-f
RewriteCond %{REQUEST_FILENAME} !-d
RewriteRule ^ index.php [L]
```

- `RewriteRule` с флагом `[P,L]` проксирует запрос через `mod_proxy`; для простого проксирования используй `ProxyPass`/`ProxyPassReverse`.
- Не включай `Options +Indexes` и `Options +MultiViews` (последний может приводить к неожиданному выбору файлов).
- Закрывай служебные файлы и каталоги:

```apache
<FilesMatch "^\.(env|git|htaccess|htpasswd|DS_Store)">
    Require all denied
</FilesMatch>
<DirectoryMatch "/\.(git|svn)">
    Require all denied
</DirectoryMatch>
```

- Не храни в `.htaccess` секреты и не давай права на запись посторонним; файл читается веб-сервером при каждом запросе.
- `AllowOverride` задаёт, какие директивы разрешены в `.htaccess` (`AuthConfig`, `FileInfo`, `Options`, `Limit`, `Indexes`); давай минимальный набор, а не `All`.

## Шаг 5. TLS и Let's Encrypt

- Certbot для Apache: `certbot --apache` (автоматически правит конфигурацию — делай на копии/в системе контроля версий) или `certbot certonly --webroot -w /var/www/letsencrypt -d example.com`. Проверь, что порт 80 открыт и доступен каталог `/.well-known/acme-challenge/`.
- В `VirtualHost` указывай `fullchain.pem` в `SSLCertificateFile` и `privkey.pem` в `SSLCertificateKeyFile`; отдельный `SSLCertificateChainFile` устарел в Apache 2.4.8+.
- Продление: `certbot renew --dry-run`, системный таймер certbot, хук перезагрузки (`--deploy-hook "systemctl reload apache2"` или `apachectl graceful`).
- `SSLProtocol all -SSLv3 -TLSv1 -TLSv1.1` оставляет TLS 1.2 и 1.3; не включай устаревшие протоколы и слабые шифры.
- Проверяй сертификат и цепочку:

```sh
openssl s_client -connect example.com:443 -servername example.com </dev/null 2>/dev/null | openssl x509 -noout -subject -issuer -dates -ext subjectAltName
curl -vI https://example.com/
```

- Приватные ключи доступны только root; каталог `/etc/letsencrypt/live` не должен быть доступен по HTTP и не должен попадать в резервные копии без защиты.

## Шаг 6. Обратный прокси и заголовки

- `ProxyPass`/`ProxyPassReverse` пробрасывают трафик на upstream. Завершай путь слэшем согласованно с правилами приложения: `ProxyPass /app/ http://127.0.0.1:8080/` срезает префикс `/app/`.
- `ProxyPreserveHost On` передаёт исходный `Host`; при необходимости добавь `RequestHeader set X-Forwarded-For "%{REMOTE_ADDR}s"` (или настрой `mod_remoteip`) и `RequestHeader set X-Forwarded-Proto "https"`.
- Для WebSocket используй `mod_proxy_wstunnel` и правила `ProxyPass /ws/ ws://127.0.0.1:8080/ws/` (проверь наличие модуля в `apache2ctl -M`).
- Ограничивай методы в `Location` через `<LimitExcept GET POST HEAD> Require all denied </LimitExcept>`, если это поддерживается приложением.
- За прокси реальный IP клиента приходит в `X-Forwarded-For`; настрой `mod_remoteip` (`RemoteIPHeader X-Forwarded-For`, `RemoteIPTrustedProxy <адрес балансировщика>`) и только для доверенных прокси.

## Шаг 7. Проверка конфигурации и перезагрузка

```sh
apachectl configtest            # или apache2ctl configtest / httpd -t
apachectl -S                    # карта виртуальных хостов
apachectl -M                    # загруженные модули
apachectl graceful              # плавная перезагрузка (Debian/Ubuntu)
systemctl reload apache2        # или systemctl reload httpd
systemctl status apache2
```

- Всегда проверяй `configtest` перед перезагрузкой; при ошибке не перезагружай сервис.
- `graceful` завершает текущие соединения корректно и подхватывает новый конфиг; `restart` — жёсткий перезапуск, его используй только при необходимости.
- После перезагрузки проверь `error.log`, `access.log`, `curl -v` и `ss -ltnp`.

## Шаг 8. Диагностика

| Симптом | Что проверить |
|---|---|
| 500 Internal Server Error | синтаксис `.htaccess` (запись в `error.log`), права на файлы, `AllowOverride`, ошибки в `mod_rewrite`, лимиты памяти |
| 403 Forbidden | права каталога/файла, `Require`, `Options`, `FollowSymLinks`, SELinux, индексный файл |
| 404 Not Found | `DocumentRoot`, `Alias`, `RewriteRule`, `ProxyPass`, регистр имени, `.htaccess` |
| 502 Bad Gateway | upstream не запущен или неверный адрес, SELinux (`httpd_can_network_connect`), таймаут; смотри `error.log` и `curl` к upstream |
| 503 Service Unavailable | перегрузка (MaxRequestWorkers), `mod_evasive`/WAF, остановленный сервис |
| Сайт открывается не тот | `apachectl -S`, порядок загрузки `sites-enabled`, `ServerName`, `NameVirtualHost`/IPv6 |
| Не запускается после правки | `apachectl configtest`, дубликаты `Listen`, отсутствующие модули, синтаксис `<VirtualHost>` |

Полезные команды: `tail -f /var/log/apache2/error.log` (или `/var/log/httpd/error_log`), `apachectl -V`, `curl -v`, `ss -ltnp`, `ss -tanp`, `getenforce`, `ausearch -m avc -ts recent` (SELinux). Модуль `status` даёт страницу `/server-status`, но её нужно открыть только для `127.0.0.1` и закрыть снаружи.

## Шаг 9. Безопасность

- `ServerTokens Prod` и `ServerSignature Off` — не раскрывать версию и ОС; `TraceEnable Off`.
- Заголовки безопасности: `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, `Content-Security-Policy` (по приложению), `X-Frame-Options`/`frame-ancestors`. Убирай лишние заголовки (`Header unset X-Powered-By`, `Header unset Server`).
- Отключай листинг каталогов (`Options -Indexes`), `MultiViews`, неиспользуемые модули; не публикуй `/server-status`, `/server-info`, админ-панели и метрики.
- Ограничивай размеры и таймауты: `LimitRequestBody`, `LimitRequestFields`, `LimitRequestFieldSize`, `Timeout`, `KeepAliveTimeout`, `RequestReadTimeout` (модуль `reqtimeout`).
- Ограничивай методы (`<LimitExcept>`), доступ по IP (`Require ip`), используй `fail2ban` для перебора и WAF (ModSecurity с OWASP CRS), если он принят.
- Запускай Apache от непривилегированного пользователя (`www-data`/`apache`), ограничивай права на `DocumentRoot` и логи, не давай процессу лишних возможностей. Для PHP предпочитай `php-fpm` вместо `mod_php` (см. `koda-php`).
- Обновляй Apache и модули по бюллетеням; после обновления проверяй `configtest` и перезагружай. Не устанавливай сторонние модули из непроверенных источников.

## Чек-лист перед сдачей

- [ ] `apachectl configtest` проходит, `apachectl -S` показывает правильные виртуальные хосты.
- [ ] Включены только нужные модули, TLS настроен с валидным сертификатом и современными протоколами.
- [ ] `AllowOverride` минимален, `.htaccess` не содержит секретов, листинг каталогов и `MultiViews` отключены.
- [ ] Заданы заголовки безопасности, `ServerTokens Prod`, `ServerSignature Off`, `TraceEnable Off`.
- [ ] Для прокси передаются `Host` и `X-Forwarded-*`, реальный IP настроен только для доверенных прокси.
- [ ] Права на файлы, логи и ключи минимальны; продление сертификатов и перезагрузка автоматизированы и проверены.
