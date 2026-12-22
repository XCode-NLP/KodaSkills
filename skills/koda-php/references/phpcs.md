# PHP_CodeSniffer и PHPCBF: стандарты кодирования

При необходимости и после согласования добавь зависимость для разработки: `composer require --dev squizlabs/php_codesniffer`.

Открой готовый файл [конфигурации](../assets/phpcs.xml.dist). Проверь результат из корня проекта командой `vendor/bin/phpcs --standard=phpcs.xml.dist -s`.

`phpcs` проверяет код на соответствие стандарту, `phpcbf` автоматически исправляет безопасные нарушения.

Документация: [репозиторий PHP_CodeSniffer](https://github.com/PHPCSStandards/PHP_CodeSniffer), [справочник по набору правил](https://github.com/PHPCSStandards/PHP_CodeSniffer/wiki/Annotated-Ruleset), [стандарты и сниффы](https://github.com/PHPCSStandards/PHP_CodeSniffer/wiki).

## Стандарты и дополнительные наборы

- `PSR12` — встроенный стандарт PHPCS 3.x;
- Для PER проверь список установленных стандартов командой `vendor/bin/phpcs -i`. Если нужного набора нет, используй [PHP CS Fixer](php-cs-fixer.md) с поддержкой выбранной редакции.
- `slevomat/coding-standard` — строгие сниффы для современного PHP (обязательные типы, `declare(strict_types=1)`, сортировка `use`, неиспользуемые импорты, запрет устаревших конструкций);
- `drupal/coder` (`Drupal`, `DrupalPractice`) — стандарт для модулей и тем Drupal;
- `joomla/coding-standards` — стандарт для расширений Joomla.

## Основные команды

```bash
# Проверка всего проекта по phpcs.xml.dist
vendor/bin/phpcs

# Автоисправление нарушений
vendor/bin/phpcbf

# Проверка только изменённых PHP-файлов относительно main
git diff -z --name-only --diff-filter=ACMR origin/main...HEAD -- '*.php' | xargs -0 -r vendor/bin/phpcs
```

Для незакоммиченных локальных изменений используй `git diff --name-only --diff-filter=ACMR HEAD -- '*.php'`.
