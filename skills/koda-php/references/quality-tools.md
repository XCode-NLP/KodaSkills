# Инструменты контроля качества PHP-кода

Используй это руководство, когда настраиваешь статический анализ, стиль кода, метрики сложности, тестирование или единый CI-пайплайн в PHP-проекте.

| Задача                                    | Инструкция                           | Конфигурация                                                        |
|-------------------------------------------|--------------------------------------|---------------------------------------------------------------------|
| статический анализ                        | [PHPStan](phpstan.md)                | [`assets/phpstan.neon.dist`](../assets/phpstan.neon.dist)           |
| метрики и признаки проблем в коде         | [PHPMD](phpmd.md)                    | [`assets/phpmd.xml`](../assets/phpmd.xml)                           |
| стандарты кодирования                     | [PHP_CodeSniffer и PHPCBF](phpcs.md) | [`assets/phpcs.xml.dist`](../assets/phpcs.xml.dist)                 |
| форматирование и миграция синтаксиса      | [PHP CS Fixer](php-cs-fixer.md)      | [`assets/.php-cs-fixer.dist.php`](../assets/.php-cs-fixer.dist.php) |
| тестирование и строгий режим              | [PHPUnit](phpunit.md)                | [`assets/phpunit.xml.dist`](../assets/phpunit.xml.dist)             |
| покрытие строк                            | [PCOV](coverage.md)                  | [`assets/pcov.ini`](../assets/pcov.ini)                             |
| отладка, профилирование и покрытие ветвей | [Xdebug](xdebug.md)                  | [`assets/xdebug.ini`](../assets/xdebug.ini)                         |
| единый порядок запуска локально и в CI    | [Composer и CI](composer-qa.md)      | [`assets/composer-scripts.json`](../assets/composer-scripts.json)   |

## Документация инструментов

- [PHPStan](https://phpstan.org/user-guide/getting-started) — статический анализ.
- [PHPMD](https://phpmd.org/documentation/index.html) — метрики и признаки проблем в коде.
- [PHP_CodeSniffer](https://github.com/PHPCSStandards/PHP_CodeSniffer) — стандарты кодирования.
- [PHP CS Fixer](https://cs.symfony.com/) — форматирование и миграция синтаксиса.
- [PHPUnit](https://docs.phpunit.de/en/12.5/) — тестирование.
- [PCOV](https://github.com/krakjoe/pcov) — покрытие строк.
- [Xdebug](https://xdebug.org/docs/) — отладка, профилирование и покрытие.
- [Composer](https://getcomposer.org/doc/) — зависимости и сценарии.

## Инвентаризация проекта

Прежде чем устанавливать пакеты или создавать конфиги, проверь, что уже есть в проекте:

1. Прочитай `composer.json`:
   - версия PHP в `require.php` (определяет доступные версии инструментов и наборы правил миграции);
   - фреймворк (`laravel/framework`, `symfony/*`, `drupal/core`, `doctrine/orm` и т.д.) — от этого зависит выбор расширений PHPStan и стандартов `phpcs`;
   - существующие пакеты в `require-dev` и команды в секции `scripts`.
2. Проверь установленные бинарники в `vendor/bin/`:
   - `phpstan`, `phpmd`, `phpcs`, `phpcbf`, `php-cs-fixer`, `phpunit`.
3. Найди существующие конфиги в корне проекта:
   - `phpstan.neon`, `phpstan.neon.dist`, `phpstan-baseline.neon`;
   - `phpmd.xml`, `phpmd.xml.dist`;
   - `phpcs.xml`, `phpcs.xml.dist`, `.phpcs.xml`;
   - `.php-cs-fixer.php`, `.php-cs-fixer.dist.php`;
   - `phpunit.xml`, `phpunit.xml.dist`.

Если конфиг уже существует, адаптируй его, а не перезаписывай с нуля. Если в проекте настроены собственные Composer-скрипты (например, `composer qa` или `composer check`), используй их.

## Проверка результата

- [ ] Выполнена инвентаризация `composer.json`, `vendor/bin/` и существующих конфигов; конфиги проекта не перезаписаны вслепую.
- [ ] `composer validate --strict` и `composer audit --locked` проходят без ошибок.
- [ ] `php-cs-fixer` и `phpcs` не конфликтуют между собой; проверка стиля проходит с нулевым кодом выхода.
- [ ] `phpstan analyse` проходит без новых ошибок; ошибки исправлены типами и проверками, а не скрыты через `@phpstan-ignore`.
- [ ] Для старого кода используется baseline (`phpstan-baseline.neon`), а не понижение уровня анализа.
- [ ] `phpmd` настроен через `phpmd.xml` с явными порогами и проходит без нарушений.
- [ ] Тесты на PHPUnit 11/12 используют атрибуты `#[Test]`, `#[DataProvider]`, `#[CoversClass]`, включён строгий режим (`failOnWarning`, `failOnRisky`, `beStrictAboutOutputDuringTests`), все тесты зелёные.
- [ ] Единая команда `composer qa` (или эквивалент в CI) воспроизводимо прогоняет все проверки.
