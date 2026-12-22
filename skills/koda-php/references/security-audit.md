# Аудит безопасности PHP и экосистемы

Навык задаёт воспроизводимый процесс аудита PHP-приложений: от проверки версий рантайма и зависимостей до анализа конфигураций веб-сервера и прикладного кода.

Конкретные уязвимости и минимальные безопасные версии меняются постоянно, поэтому в руководстве нет их фиксированного перечня за год. Сверяй актуальные данные по официальным источникам, перечисленным в шаге 2.

**Режим работы по умолчанию — только чтение и отчёт.** Не обновляй пакеты, не правь `php.ini`, конфигурации веб-сервера и исходный код без явного запроса пользователя «исправь», «обнови» или «примени митигацию».

## Шаг 1. Инвентаризация реального окружения

Никогда не суди о продакшене по локальной версии CLI. Собери фактические версии всех слоёв:

```bash
php -v
php-fpm -v 2>/dev/null || php-fpm8.4 -v 2>/dev/null || true
frankenphp version 2>/dev/null || true
rr version 2>/dev/null || true
php --ri swoole 2>/dev/null | head -n 5 || true
composer --version 2>/dev/null || true
composer audit --locked 2>/dev/null || true
```

Проверь:
- базовые Docker-образы (`Dockerfile`, `compose.yaml`) — `composer update` не обновляет PHP и не пересобирает образ FrankenPHP/PHP-FPM/Swoole/RoadRunner;
- SAPI и серверы в продакшене: `php-fpm`, Apache `mod_php`, `php-cgi`, `frankenphp` (worker или classic mode), `roadrunner`, HTTP-сервер Swoole;
- `composer.lock` на версии фреймворков и CMS (`laravel/framework`, `symfony/*`, `drupal/core`, `spiral/roadrunner-http`, `filament/filament` и т.д.);
- версии расширений и дополнений CMS (Joomla: JCE, iCagenda, Page Builder CK, SP Page Builder; Drupal: contrib-модули; MODX: Gallery Extra и др.).

## Шаг 2. Сверка версий с официальными источниками

Не полагайся на список версий из этого навыка: он устаревает. Для каждого компонента определи актуальную минимальную безопасную версию по первоисточнику.

| Компонент        | Где проверять                                                                                                                                                                                                                     |
|------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| PHP              | [поддерживаемые ветки](https://www.php.net/supported-versions.php), [архив новостей и релизов](https://www.php.net/news), [список изменений](https://www.php.net/ChangeLog-8.php), [бюллетени безопасности](https://www.php.net/) |
| Composer         | `composer audit --locked`, [релизы Composer](https://github.com/composer/composer/releases), [GitHub Security Advisories](https://github.com/advisories)                                                                          |
| Laravel и пакеты | [Laravel Security Advisories](https://github.com/laravel/framework/security/advisories), релизы `laravel/framework`                                                                                                               |
| Symfony          | [Symfony Security Advisories](https://symfony.com/blog/category/security-advisories), релизы компонентов                                                                                                                          |
| FrankenPHP       | [релизы FrankenPHP](https://github.com/php/frankenphp/releases), [GitHub Security Advisories](https://github.com/advisories)                                                                                                      |
| RoadRunner       | [релизы RoadRunner](https://github.com/roadrunner-server/roadrunner/releases), [PKSA](https://packagist.org/security-advisories), `spiral/roadrunner-http`                                                                       |
| Swoole           | [релизы Swoole](https://github.com/swoole/swoole-src/releases), [GitHub Security Advisories](https://github.com/advisories)                                                                                                        |
| Temporal PHP SDK | [релизы temporal/sdk](https://github.com/temporalio/sdk-php/releases), [документация Temporal](https://docs.temporal.io/), [GitHub Security Advisories](https://github.com/advisories)                                            |
| Drupal           | [Drupal Security Advisories](https://www.drupal.org/security), `drush pm:security`                                                                                                                                                |
| Joomla           | [Joomla Security Centre](https://developer.joomla.org/security-centre.html)                                                                                                                                                       |
| MODX             | [MODX Security](https://modx.com/security), [GitHub Security Advisories](https://github.com/modxcms/revolution/security/advisories)                                                                                               |
| Общие базы       | [NVD](https://nvd.nist.gov/), [CVE.org](https://www.cve.org/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog)                                                                                           |

Правила сверки:
- учитывай ветку и срок её поддержки: для PHP проверь, не находится ли ветка в состоянии security fixes only или end of life;
- для каждой находки фиксируй идентификатор, затронутые диапазоны версий, условия эксплуатации и версию с исправлением;
- если данные из разных источников расходятся, отдавай приоритет бюллетеню поставщика и указывай это в отчёте;
- не утверждай, что уязвимость подтверждена, если не проверил её по первоисточнику и не сопоставил с фактической версией.

**Правило:** после обновления PHP обязателен полный перезапуск всех worker-процессов (`php-fpm`, `frankenphp`, `apache2`, `rr`, Swoole). Если бюллетень CMS требует запустить обновление базы или скрипт миграции, выполни его по инструкции поставщика.

## Шаг 3. Аудит конфигураций рантайма и веб-сервера

Проверь параметры, которые усиливают защиту или временно смягчают уязвимости (читать именно FPM/web-конфиг, а не только CLI):

```bash
# Настройки PHP-FPM / php.ini
php-fpm -i 2>/dev/null | grep -E "session\.(save_handler|serialize_handler|upload_progress\.enabled)|fatal_error_backtraces|zend\.exception_ignore_args|register_argc_argv|cgi\.fix_pathinfo|opcache\.jit|display_errors|expose_php"
php-fpm -tt 2>&1 | grep -E "catch_workers_output|events\.mechanism"

# Повторное использование FastCGI-соединений
grep -Rn "fastcgi_keep_conn" /etc/nginx/ 2>/dev/null || true
grep -Rn "enablereuse" /etc/apache2/ /etc/httpd/ 2>/dev/null || true
```

Обязательные проверки конфигурации:
- `display_errors = 0`, `expose_php = 0`, `log_errors = 1`;
- `session.upload_progress.enabled = 0` в `php.ini` / пуле FPM (`ini_set()` в коде срабатывает слишком поздно);
- `session.save_handler` — предпочтительно Redis или другое атомарное хранилище вместо `files`, а также `session.cookie_httponly = 1`, `session.cookie_secure = 1`, `session.cookie_samesite = Lax|Strict`, `session.use_strict_mode = 1`;
- `zend.exception_ignore_args = 1` — исключает утечку секретов и аргументов в трассировках;
- `register_argc_argv = Off` для веб-SAPI — снижает риск подмены CLI-аргументов через HTTP-запрос;
- `cgi.fix_pathinfo = 0` при использовании `php-cgi`;
- `opcache.jit = disable` или `opcache.jit_buffer_size = 0`, если JIT не нужен;
- `catch_workers_output = no` в пулах PHP-FPM, если он включён без необходимости (в официальных Docker-образах может быть включён по умолчанию);
- отключи повторное использование FastCGI-соединений (`fastcgi_keep_conn`, `enablereuse`), если нет причин его сохранять;
- Apache `mod_php`: рассмотри миграцию на `php-fpm` — `mod_php` выполняет PHP внутри процесса веб-сервера и исторически получает критические уязвимости, затрагивающие именно этот SAPI;
- порт PHP-FPM (`:9000`) и сокет доступны только локальному фронтенду и никогда не торчат в сеть;
- в CMS-проектах физически удалены и заблокированы веб-сервером установщики: `/install.php` (Drupal), `/installation/` (Joomla), `/setup/` и копии `setup_old/`, `setup.bak/` (MODX).

Практические конфигурации PHP-FPM с Nginx, Apache2 и Caddy — в [руководстве по веб-серверам](web-servers.md), особенности контейнеров и Xdebug — в [руководстве по Docker](docker.md). Для FrankenPHP, Swoole и RoadRunner проверь их собственные конфигурации: закрытие `.env` и `vendor/`, доступность `rpc`, `metrics` и `status` только локально, лимиты `num_workers`/`max_jobs`/`max_request`, отсутствие отладочного режима и утечек состояния между запросами. Подробности — в [руководстве по FrankenPHP](frankenphp.md), [руководстве по Swoole](swoole.md) и [руководстве по RoadRunner](roadrunner.md). Для Temporal дополнительно проверь TLS/mTLS, отсутствие PII и секретов в истории Workflow и изоляцию Task Queues — см. [руководство по Temporal](temporal.md).

## Шаг 4. Аудит прикладного кода (OWASP + PHP-специфика)

Проверь кодовую базу (через `grep_search` и чтение критических модулей) по категориям:

1. **Инъекции SQL и команд:**
   - Нет интерполяции переменных в SQL (`"SELECT ... $id"`), только подготовленные запросы с `PDO::ATTR_EMULATE_PREPARES => false` и кодировкой `utf8mb4` (избегать многобайтовых кодировок вроде `gb18030`).
   - Идентификаторы (`ORDER BY`, имена колонок/таблиц) проходят строгий белый список.
   - Нет недоверенных данных в `exec()`, `shell_exec()`, `system()`, `passthru()`, `proc_open()`, `popen()`, 5-м аргументе `mail()`; при необходимости — `escapeshellarg()` в UTF-8 локали или передача аргументов массивом в `proc_open()`.
2. **Десериализация и файловые операции:**
   - Запрещён `unserialize()` на любом внешнем вводе (включая куки, кэш, очереди); если неизбежен — только `['allowed_classes' => false]`, но лучше JSON.
   - Нет `phar://` и недоверенных путей в `file_get_contents()`, `include`/`require`, `fopen()`, `unlink()`, `move_uploaded_file()`.
   - Загрузка файлов: проверка MIME по содержимому (`finfo`), генерация случайного имени, хранение вне web root или отключение исполнения PHP в директории загрузок.
   - Symfony DTO: проверь классы с `UploadedFile` / `\SplFileInfo` и `#[MapRequestPayload]` — десериализация не должна позволять подсунуть произвольный файл сервера.
3. **Аутентификация, авторизация и сессии:**
   - Laravel: проверь `config/auth.php` на нестандартные драйверы и слабые настройки, `APP_DEBUG=false`, ротацию `APP_KEY`, политики доступа (IDOR).
   - Symfony: проверь `config/packages/security.yaml` на `methods:` в `access_control` и firewall, подписанные URI (`#[IsSignatureValid]`, `framework.fragments`).
   - Пароли хэшируются через `password_hash(..., PASSWORD_ARGON2ID)` или `PASSWORD_BCRYPT`; сравнение токенов и подписей — только `hash_equals()`.
   - Регенерация ID сессии при логине и смене прав (`session_regenerate_id(true)`), инвалидация всех сессий при смене пароля.
4. **XSS, CSRF, SSRF и заголовки:**
   - Контекстное экранирование (`htmlspecialchars($s, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8')`, автоэкранирование Twig/Blade; проверка всех `{!! !!}` и `|raw`).
   - CSRF-токены на всех изменяющих запросах; проверка `SameSite` и `Origin`/`Referer`.
   - SSRF: запрет обращений по пользовательским URL к `127.0.0.0/8`, `169.254.169.254`, RFC1918, `::1` после DNS-разрешения; проверь коннекторы генерации превью (phpThumb в MODX, ImageMagick/GD).
   - В FrankenPHP worker mode и RoadRunner: нет утечки состояния между запросами (статические свойства, синглтоны, `$_SESSION`, `putenv()`).
5. **Секреты и цепочка поставок:**
   - `.env`, `config.inc.php`, `configuration.php`, `settings.php` не попадают в Git и недоступны по HTTP.
   - `composer.lock` закоммичен, `composer audit --locked` встроен в CI, `allow-plugins` ограничен белым списком, нет недоверенных кастомных репозиториев.

## Шаг 5. Формат итогового отчёта

Всегда оформляй результат аудита структурированно:

1. **Область проверки и ограничения** (что удалось проверить, к каким серверам/конфигам не было доступа — отсутствие находок без проверки не означает безопасность).
2. **Инвентарь версий** (PHP CLI/FPM/SAPI, FrankenPHP/RoadRunner, Composer, фреймворк/CMS, ключевые пакеты/расширения).
3. **Таблица находок** (от `Critical` к `Low`):
   - Серьёзность и CVE/GHSA (если применимо)
   - Компонент и доказательство (файл, строка, вывод команды)
   - Сценарий эксплуатации и условия достижимости
   - Конкретное исправление (целевая версия + временная митигация)
   - Способ проверки после исправления
4. **План срочных действий** (приоритет 1: обновление PHP и перезапуск процессов → приоритет 2: патчи фреймворка/CMS и удаление инсталляторов → приоритет 3: правки конфигов, Composer и кода).

## Критерий завершения

Аудит завершён, когда:
- проверены фактические версии PHP, SAPI, Composer и фреймворка/CMS по актуальным официальным источникам;
- проверены ключевые директивы конфигурации и доступность установщиков (для CMS);
- выполнен поиск опасных паттернов в коде и аудит `composer.lock`;
- каждая находка подтверждена конкретным файлом/командой, а непроверенные области явно перечислены.
