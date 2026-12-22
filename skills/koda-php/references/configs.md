# Конфигурации средств проверки PHP

Готовые файлы лежат в [`assets/`](../assets). Скопируй нужный в корень проекта и адаптируй пути и версии. [Порядок выбора инструментов](quality-tools.md).

Документация к конфигурациям: [PHPStan](https://phpstan.org/config-reference), [PHPMD](https://phpmd.org/documentation/creating-a-ruleset.html), [PHP_CodeSniffer](https://github.com/PHPCSStandards/PHP_CodeSniffer/wiki/Annotated-Ruleset), [PHP CS Fixer](https://cs.symfony.com/doc/config.html), [PHPUnit](https://docs.phpunit.de/en/12.5/configuration.html), [PCOV](https://github.com/krakjoe/pcov#configuration), [Xdebug](https://xdebug.org/docs/all_settings), [Composer](https://getcomposer.org/doc/articles/scripts.md).

| Инструмент      | Готовый файл                                                        | Инструкция                    |
|-----------------|---------------------------------------------------------------------|-------------------------------|
| PHPStan         | [`assets/phpstan.neon.dist`](../assets/phpstan.neon.dist)           | [PHPStan](phpstan.md)         |
| PHPMD           | [`assets/phpmd.xml`](../assets/phpmd.xml)                           | [PHPMD](phpmd.md)             |
| PHP_CodeSniffer | [`assets/phpcs.xml.dist`](../assets/phpcs.xml.dist)                 | [PHPCS](phpcs.md)             |
| PHP CS Fixer    | [`assets/.php-cs-fixer.dist.php`](../assets/.php-cs-fixer.dist.php) | [PHP CS Fixer](php-cs-fixer.md) |
| PHPUnit         | [`assets/phpunit.xml.dist`](../assets/phpunit.xml.dist)             | [PHPUnit](phpunit.md)         |
| PCOV            | [`assets/pcov.ini`](../assets/pcov.ini)                             | [PCOV](coverage.md)           |
| Xdebug          | [`assets/xdebug.ini`](../assets/xdebug.ini)                         | [Xdebug](xdebug.md)           |
| SPX             | [`assets/spx.ini`](../assets/spx.ini)                               | [SPX](spx.md)                 |
| Xdebug в Docker | [`assets/docker-xdebug.ini`](../assets/docker-xdebug.ini)           | [Docker](docker.md)           |
| Nginx + PHP-FPM | [`assets/nginx-php.conf`](../assets/nginx-php.conf)                 | [Веб-серверы](web-servers.md) |
| Apache2 + FPM   | [`assets/apache-php.conf`](../assets/apache-php.conf)               | [Веб-серверы](web-servers.md) |
| Caddy + PHP-FPM | [`assets/Caddyfile`](../assets/Caddyfile)                           | [Веб-серверы](web-servers.md) |
| Composer        | [`assets/composer-scripts.json`](../assets/composer-scripts.json)   | [Composer и CI](composer-qa.md) |

## Как применить примеры

1. Сравни настройки в корне проекта с командами CI. Локальный файл без `.dist` может переопределять общий. Для воспроизведения ошибки явно передай путь к той же конфигурации, что использует CI.
2. В [PHPStan](phpstan.md) и [PHPMD](phpmd.md) настрой область анализа и пороги. Сначала получи отчёт, затем по каждому исключению проверь, почему оно нужно.
3. Выбери один основной форматировщик: [PHP_CodeSniffer с PHPCBF](phpcs.md) или [PHP CS Fixer](php-cs-fixer.md). Не включай исправления в обязательную проверку.
4. В [PHPUnit](phpunit.md) раздели пути тестов и проверяемого кода. Проверь, что выбранная группа действительно содержит тесты. Для покрытия строк используй [PCOV](coverage.md), для ветвей, отладки и профилирования — [Xdebug](xdebug.md).
5. После успешного запуска каждой команды по отдельности добавь их в [сценарии Composer](composer-qa.md). Сравни результаты `composer qa` локально и в CI.
6. Для веб-сервера возьми пример из [`assets/nginx-php.conf`](../assets/nginx-php.conf), [`assets/apache-php.conf`](../assets/apache-php.conf) или [`assets/Caddyfile`](../assets/Caddyfile) и адаптируй путь к сокету FPM, корень приложения и домен. Для контейнера используй [`assets/docker-xdebug.ini`](../assets/docker-xdebug.ini) только в образе для разработки.
7. Конфигурации FrankenPHP, Swoole, RoadRunner и Temporal (`Caddyfile`, `php.ini`, `.rr.yaml`, `Dockerfile`) смотри в [руководстве по FrankenPHP](frankenphp.md), [руководстве по Swoole](swoole.md), [руководстве по RoadRunner](roadrunner.md) и [руководстве по Temporal](temporal.md).
