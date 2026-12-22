# PHPMD: метрики и code smells

При необходимости и после согласования добавь зависимость для разработки: `composer require --dev phpmd/phpmd`.

Открой готовый файл [конфигурации](../assets/phpmd.xml). Проверь результат из корня проекта командой `vendor/bin/phpmd src text phpmd.xml`.

PHPMD отслеживает архитектурные проблемы, высокую сложность и неиспользуемый код.

Документация: [создание набора правил](https://phpmd.org/documentation/creating-a-ruleset.html), [список правил](https://phpmd.org/rules/index.html).

## Наборы правил

- `cleancode` — булевы флаги, `else` после `return`, статические вызовы, `UndefinedVariable`;
- `codesize` — цикломатическая сложность, NPath-сложность, длина методов/классов, число параметров;
- `controversial` — соглашения об именовании (camelCase, superglobals);
- `design` — избыточное связывание (CBO), глубина наследования, `eval`, `exit`, `goto`;
- `naming` — слишком короткие/длинные имена, конструкторы с именем класса;
- `unusedcode` — неиспользуемые приватные поля, методы, локальные переменные и параметры.

## Настройка порогов и исключений в `phpmd.xml`

Запуск с стандартными правилами часто даёт шум на реальных фреймворках. Всегда храни явный `phpmd.xml`:

- настраивай адекватные пороги: `CyclomaticComplexity` (обычно `10`), `NPathComplexity` (`200`), `ExcessiveMethodLength` (`80–100` строк), `ExcessiveClassLength` (`500–1000` строк);
- исключай `StaticAccess` для проектов с фасадами Laravel, именованными конструкторами (`DateTimeImmutable::createFromFormat`, `Uuid::v4()`) и фабричными методами, либо перечисляй разрешённые классы в свойстве `exceptions`;
- в `ShortVariable` добавляй исключения для общепринятых коротких имён (`id`, `io`, `db`, `em`).

Запуск:

```bash
vendor/bin/phpmd src text phpmd.xml
```
