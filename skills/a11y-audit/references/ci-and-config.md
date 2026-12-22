# CI и конфигурация сканирования

Используй этот справочник, когда пользователь просит автоматизировать проверки или подготовить `.a11y-web-config.json`. CI не заменяет ручной аудит: он фиксирует только автоматически обнаружимые нарушения.

## 1. Конфигурация `.a11y-web-config.json`

Ниже — схема, которую этот навык использует для повторяемых проверок. Создавай файл только после согласования с пользователем.

```json
{
  "target": {
    "wcagVersion": "2.2",
    "level": "AA"
  },
  "pages": [
    "http://localhost:3000/",
    "http://localhost:3000/login",
    "http://localhost:3000/catalog"
  ],
  "exclude": [
    "/logout",
    "/admin/delete"
  ],
  "tags": ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa"],
  "disabledRules": [],
  "severity": {
    "failOn": ["critical", "serious"]
  },
  "crawl": {
    "enabled": false,
    "maxPages": 50
  },
  "screenshots": {
    "enabled": false,
    "fullPage": true,
    "outputDir": "screenshots"
  },
  "outputDir": "."
}
```

| Поле                  | Назначение                                                     |
|-----------------------|----------------------------------------------------------------|
| `target.wcagVersion`  | `2.1` или `2.2`                                                |
| `target.level`        | Целевой уровень, обычно `AA`                                   |
| `pages`               | Явный список URL; имеет приоритет над обходом                  |
| `exclude`             | URL или пути, которые нельзя открывать                         |
| `tags`                | Теги axe; для WCAG 2.2 AA используй все пять                   |
| `disabledRules`       | Осознанно отключённые правила; каждое требует причины в отчёте |
| `severity.failOn`     | Критичность, при которой CI завершается ошибкой                |
| `crawl.enabled`       | Включает обход внутренних ссылок                               |
| `crawl.maxPages`      | Ограничение обхода, по умолчанию 50                            |
| `screenshots.enabled` | Создавать реальные снимки экрана                               |
| `outputDir`           | Каталог для JSON и отчёта                                      |

Не помещай в конфигурацию логины, пароли, токены и cookies. Храни только ссылку на переменную окружения или имя файла секрета, который не коммитится.

## 2. GitHub Actions

```yaml
name: Web Accessibility Audit

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]
  schedule:
    - cron: '0 6 * * 1'

jobs:
  accessibility-audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Настроить Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '24'

      - name: Установить зависимости
        run: npm ci

      - name: Запустить приложение
        run: npm start &
        env:
          CI: true

      - name: Дождаться готовности
        run: npx wait-on http://localhost:3000 --timeout 30000

      - name: Запустить axe-core
        run: |
          npx @axe-core/cli http://localhost:3000 \
            --tags wcag2a,wcag2aa,wcag21a,wcag21aa,wcag22aa \
            --save axe-results.json

      - name: Проверить порог
        run: |
          node -e "
            const fs = require('node:fs');
            const data = JSON.parse(fs.readFileSync('axe-results.json', 'utf8'));
            const results = Array.isArray(data) ? data : [data];
            const failOn = new Set(['critical', 'serious']);
            const blocking = results.flatMap(r => r.violations || [])
              .filter(v => failOn.has(v.impact));
            console.log('Blocking violations:', blocking.length);
            process.exit(blocking.length > 0 ? 1 : 0);
          "

      - name: Сохранить результат
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: accessibility-results
          path: axe-results.json
```

Если приложение не стартует командой `npm start`, замени команду на проектную. URL и порт также должны соответствовать проекту.

## 3. Azure DevOps

```yaml
trigger:
  branches:
    include:
      - main

schedules:
  - cron: '0 6 * * 1'
    displayName: Weekly Accessibility Audit
    branches:
      include:
        - main

pool:
  vmImage: ubuntu-latest

steps:
  - checkout: self

  - task: NodeTool@0
    inputs:
      versionSpec: '24.x'
    displayName: Настроить Node.js

  - script: npm ci
    displayName: Установить зависимости

  - script: npm start &
    displayName: Запустить приложение

  - script: npx wait-on http://localhost:3000 --timeout 30000
    displayName: Дождаться готовности

  - script: |
      npx @axe-core/cli http://localhost:3000 \
        --tags wcag2a,wcag2aa,wcag21a,wcag21aa,wcag22aa \
        --save axe-results.json
    displayName: Запустить axe-core

  - publish: axe-results.json
    artifact: accessibility-results
    displayName: Опубликовать результат
```

## 4. Универсальный сценарий CI

```bash
#!/usr/bin/env bash
set -euo pipefail

URL="${1:-http://localhost:3000}"
OUTPUT="${2:-axe-results.json}"

# Запусти axe и сохрани результат.
npx @axe-core/cli "$URL" \
  --tags wcag2a,wcag2aa,wcag21a,wcag21aa,wcag22aa \
  --save "$OUTPUT"

# Заверши с ошибкой при Critical или Serious.
node -e "
  const fs = require('node:fs');
  const data = JSON.parse(fs.readFileSync('$OUTPUT', 'utf8'));
  const results = Array.isArray(data) ? data : [data];
  const failOn = new Set(['critical', 'serious']);
  const blocking = results.flatMap(r => r.violations || [])
    .filter(v => failOn.has(v.impact));
  if (blocking.length) {
    console.error('Нарушения Critical/Serious:', blocking.length);
    process.exit(1);
  }
"
```

Использование:

```bash
chmod +x scripts/audit-web.sh
./scripts/audit-web.sh http://localhost:3000 axe-results.json
```

## 5. Особые случаи

### SPA

- Собери маршруты через клиентскую навигацию, а не только через HTTP-ссылки.
- Сканируй начальное состояние каждого маршрута и важные состояния после взаимодействия.
- Проверь фокус после смены маршрута и объявление заголовка страницы.
- Параметры запроса могут порождать бесконечный обход; ограничь его каноническими маршрутами.

### iframe

- Определи, принадлежит ли iframe проекту.
- Для iframe того же источника сканируй содержимое отдельно и указывай его URL.
- Для iframe другого источника зафиксируй ограничение и владельца контента.
- Проверь доступное имя iframe через `title`.

### Shadow DOM

Axe поддерживает открытый shadow DOM, но не всё. Дополнительно проверь:

- фокус при переходе между основным и теневым деревом;
- доступное имя элементов;
- делегирование фокуса;
- закрытые shadow roots, к которым инструмент может не иметь доступа.

### Лениво загружаемый контент

- Прокрути страницу и дождись загрузки изображений, списков и бесконечной ленты.
- Повтори axe после загрузки.
- Не сканируй только исходный HTML.
- Для бесконечной прокрутки заранее определи конечную точку проверки.

### Сторонние виджеты

- Карты, чаты, CAPTCHA, платёжные формы и видеоплееры проверяй отдельно.
- Фиксируй, что контролируется проектом, а что требует обращения к поставщику.
- Не считай сторонний виджет доступным только потому, что он не дал нарушений axe.

### PDF и документы

PDF, Word, Excel и презентации требуют отдельной проверки тегов, порядка чтения, таблиц и форм. Не переноси на них вывод по HTML-странице. Укажи ссылки на документы и необходимость отдельного аудита.

### Аутентификация и cookies

- Используй тестовую учётную запись или заранее подготовленный контекст браузера.
- Не записывай пароли, cookies и токены в отчёты, журналы CI и снимки экрана.
- Для разных ролей создавай отдельные контексты сканирования.
- Баннер cookie включай в область проверки: он может скрывать фокус (2.4.11).

### Закрытое промежуточное окружение

Если URL недоступен из текущей среды:

- запроси временный сетевой доступ или VPN;
- попроси запустить сканирование в контуре пользователя;
- запроси JSON axe и список выполненных ручных проверок;
- не делай вид, что сканирование выполнено.

## 6. Требования к CI-отчёту

В CI сохраняй:

- дату, commit SHA и URL;
- версии Node.js и axe-core;
- теги и отключённые правила;
- JSON с нарушениями;
- количество Critical/Serious/Moderate/Minor;
- результат проверки порога;
- ссылку на артефакт.

Регулярный CI должен ловить регрессии. Перед релизом всё равно проводи ручную проверку клавиатуры, фокуса, скринридера, reduced motion и ключевых пользовательских сценариев.
