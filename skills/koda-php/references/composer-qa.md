# Composer и CI: единый порядок запуска

Открой готовый файл [конфигурации](../assets/composer-scripts.json).

Документация: [сценарии Composer](https://getcomposer.org/doc/articles/scripts.md), [команды Composer](https://getcomposer.org/doc/03-cli.md), [аудит зависимостей](https://getcomposer.org/doc/03-cli.md#audit). Проверь результат из корня проекта командой `composer qa`.

Выполняй проверки от самых быстрых и дешёвых к самым тяжёлым, чтобы падать рано:

1. **Валидация зависимостей и аудит уязвимостей:**
   ```bash
   composer validate --strict
   composer audit --locked
   ```
2. **Стиль кода (выбери один основной инструмент, не дублируй):**
   ```bash
   vendor/bin/php-cs-fixer fix --dry-run --diff
   # или
   vendor/bin/phpcs
   ```
3. **Статический анализ типов:**
   ```bash
   vendor/bin/phpstan analyse
   ```
4. **Метрики сложности и признаки проблем в коде:**
   ```bash
   vendor/bin/phpmd src text phpmd.xml
   ```
5. **Тесты:**
   ```bash
   vendor/bin/phpunit
   ```

Объедини шаги в единый скрипт `composer qa` в `composer.json` (см. [пример сценариев](../assets/composer-scripts.json)), чтобы локальный запуск и CI выполняли идентичный набор команд.
