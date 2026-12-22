# Управление зависимостями PHP через Composer

Навык описывает детерминированную работу с `composer.json` и `composer.lock`, оптимизацию автозагрузки и защиту цепочки поставок Composer.

## Шаг 1. Проверь версию Composer и окружение

Перед любыми операциями с зависимостями проверь установленную версию и состояние конфигурации:

```sh
composer --version
composer validate --strict
composer diagnose
```

Актуальную минимальную версию Composer сверяй по [списку релизов](https://github.com/composer/composer/releases) и [GitHub Security Advisories](https://github.com/advisories?query=composer). Не опирайся на фиксированный номер из навыка: он устаревает.

Если версия ниже безопасной — обнови Composer до установки или обновления пакетов:

```sh
composer self-update --2
```

В `Dockerfile` всегда фиксируй конкретную версию образа, а не `:latest` или `:2`:

```dockerfile
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
```

## Шаг 2. Обеспечь детерминированность зависимостей

- **Приложения:** всегда коммить `composer.lock` в Git и используй в CI/продакшене только `composer install`, никогда `composer update`.
- **Библиотеки:** не коммить `composer.lock` (если политика репозитория не требует обратного); проверяй совместимость на нижней и верхней границах зависимостей (`--prefer-lowest`).
- **Фиксация платформы:** всегда указывай параметр `config.platform.php` в `composer.json`, чтобы `composer update` на машине разработчика с другой версией PHP не тянул несовместимые пакеты.
- **Точечное обновление:** обновляй конкретные пакеты вместо слепого `composer update`:

```sh
composer update vendor/package --with-dependencies
composer show --locked
composer validate --strict
```

### Команда установки для продакшена

```sh
composer install \
  --no-dev \
  --prefer-dist \
  --no-interaction \
  --optimize-autoloader \
  --classmap-authoritative
```

> Внимание: флаг `--classmap-authoritative` отключает поиск файлов на диске вне сгенерированной карты классов. Используй его, если все классы проекта строго соответствуют PSR-4/classmap и не генерируются динамически в рантайме; иначе ограничься `--optimize-autoloader`.

## Шаг 3. Безопасность цепочки поставок

Конкретные уязвимости Composer и минимальные безопасные версии меняются постоянно. Проверяй их через `composer audit --locked`, [релизы Composer](https://github.com/composer/composer/releases) и [GitHub Security Advisories](https://github.com/advisories?query=composer). Ниже — правила конфигурации и гигиены, которые остаются актуальными независимо от года.

### Обязательная защитная конфигурация `composer.json`

```json
{
    "config": {
        "platform": {
            "php": "8.4.29"
        },
        "secure-http": true,
        "sort-packages": true,
        "optimize-autoloader": true,
        "allow-plugins": {
            "phpstan/extension-installer": true
        },
        "audit": {
            "block-insecure": true,
            "abandoned": "report"
        }
    }
}
```

Правила конфигурации и гигиены цепочки поставок:
- **`allow-plugins`:** только явный белый список конкретных плагинов (`"vendor/plugin": true`).
  Никогда не ставь `"allow-plugins": true`.
  Если плагины не требуются, задай `"allow-plugins": {}`.
- **`audit.block-insecure: true`:** блокирует установку и обновление пакетов с известными уязвимостями.
- **`secure-http: true`:** запрещает загрузку пакетов по незашифрованному HTTP.
- **Сторонние репозитории:** не подключай непроверенные `repositories` (сторонние зеркала, `vcs`-ссылки на неконтролируемые форки, `artifact` из ненадёжных источников).
- **Ревью `composer.lock` в PR:** не мержи `composer.lock` из сторонних или непроверенных PR без ручной проверки диффа (`dist.url`, `source.url`, `shasum`, список новых пакетов и плагинов).
- **Удаление `p4`:** если Perforce не используется, убедись, что бинарник `p4` отсутствует в `PATH` CI-раннеров и Docker-образов — это снижает риск инъекций через источники Perforce.
- **Недоверенные пакеты в CI:** при анализе стороннего репозитория запускай установку с `--no-scripts`, чтобы исключить автоматическое выполнение произвольного кода.

## Шаг 4. Обязательные проверки и аудит в CI

Включай в каждый CI-пайплайн следующие проверки:

```sh
composer validate --strict
composer audit --locked
composer outdated --direct
```

- `composer audit --locked` проверяет версии из `composer.lock` без необходимости устанавливать `vendor/` и завершается с ненулевым кодом при найденных уязвимостях.
- `composer outdated --direct` показывает устаревшие прямые зависимости (для планирования патчей добавляй `--minor-only` или `--major-only`).

## Шаг 5. Автозагрузка PSR-4, скрипты и кэш в Docker/CI

### Автозагрузка PSR-4

Разделяй продакшен-код и тестовый/инструментальный код, чтобы тесты не попадали в образ при `--no-dev`:

```json
{
    "autoload": {
        "psr-4": {
            "App\\": "src/"
        }
    },
    "autoload-dev": {
        "psr-4": {
            "App\\Tests\\": "tests/"
        }
    }
}
```

Перегенерация карты классов отдельно от установки:

```sh
composer dump-autoload --no-dev --optimize --classmap-authoritative
```

### Скрипты Composer

Оформляй в `scripts` короткие воспроизводимые команды для локального запуска и CI (`lint`, `stan`, `test`, `audit`, `ci`).
Не вешай тяжёлые сетевые операции на `post-install-cmd` и не передавай секреты через аргументы скриптов.

### Кэширование в Docker (BuildKit)

Сначала копируй только `composer.json` и `composer.lock`, чтобы слой зависимостей кэшировался независимо от правок исходников:

```dockerfile
# конкретно эта версия образа лишь пример
FROM php:8.4.29-fpm-alpine AS builder
COPY --from=composer:2.11.2 /usr/bin/composer /usr/bin/composer

WORKDIR /app
ENV COMPOSER_ALLOW_SUPERUSER=1 \
    COMPOSER_CACHE_DIR=/tmp/composer-cache

COPY composer.json composer.lock ./
RUN --mount=type=cache,target=/tmp/composer-cache \
    composer install \
      --no-dev \
      --prefer-dist \
      --no-interaction \
      --no-scripts \
      --no-autoloader

COPY . .
RUN composer dump-autoload --no-dev --optimize --classmap-authoritative
```

### Кэширование в CI

Кэшируй директорию, которую возвращает `composer config cache-files-dir`, используя хэш `composer.lock` как ключ кэша.

## Чек-лист перед сдачей

- [ ] Версия Composer сверена с актуальными релизами и бюллетенями; в Docker образ зафиксирован по точной версии.
- [ ] `composer validate --strict` завершается без ошибок и предупреждений.
- [ ] `composer audit --locked` не выявил уязвимостей.
- [ ] В `composer.json` зафиксированы `config.platform.php`, `config.secure-http: true`, `config.audit.block-insecure: true` и строгий белый список `config.allow-plugins` (без `true`).
- [ ] Для приложения `composer.lock` синхронизирован и закоммичен; в проде используется `composer install --no-dev --prefer-dist --no-interaction --optimize-autoloader --classmap-authoritative`.
- [ ] Разделены `autoload` и `autoload-dev` (PSR-4), в Docker/CI настроен кэш Composer, бинарник `p4` отсутствует в `PATH`, если Perforce не используется.
- [ ] Проверены `composer outdated --direct` и дифф `composer.lock` (нет неожиданных репозиториев, плагинов и URL).
