# Покрытие кода в PHPUnit

Для покрытия строк выбери PCOV: он быстрее Xdebug. Для анализа ветвей и путей исполнения, а также для отладки и профилирования используй [Xdebug](xdebug.md). Не включай оба расширения одновременно. См. [настройки PHPUnit](phpunit.md) и готовый файл [`assets/pcov.ini`](../assets/pcov.ini).

1. Проверь `php --ini` и `php -m` в том же окружении, где выполняются тесты. Настройки PHP-FPM не определяют конфигурацию командной строки.
2. Выполни `vendor/bin/phpunit --no-coverage`. Сначала исправь ошибки тестов, затем собирай отчёт.
3. Запусти из корня проекта. Для XML заранее подготовь доступный для записи каталог `var/coverage`.

```bash
# PCOV: отчёт по строкам в терминале
php -d pcov.enabled=1 -d pcov.directory=src vendor/bin/phpunit --coverage-text

# PCOV: отчёт в Clover XML для CI
php -d pcov.enabled=1 -d pcov.directory=src vendor/bin/phpunit --coverage-clover=var/coverage/clover.xml
```

Если драйвер не найден, проверь `php --ri pcov`. Если отчёт пуст, сравни абсолютный путь к `src` с фильтром `source/include` и путём внутри контейнера. Убедись, что тесты действительно запускались.

Сравнивай результаты только для одинаковых групп тестов и фильтров. Покрытая строка выполнялась, но это не значит, что тест проверил результат. Для пропущенной ветви добавь входные данные и утверждение, затем повтори запуск.

Документация: [настройка PCOV](https://github.com/krakjoe/pcov#configuration), [покрытие кода в PHPUnit](https://docs.phpunit.de/en/12.5/code-coverage.html).
