# Непрерывная интеграция JS/TS-проектов

Руководство по настройке CI для JavaScript и TypeScript: проверки перед слиянием, матрица версий Node.js, кэширование, E2E и публикация. Синтаксис сверяй с документацией [GitHub Actions](https://docs.github.com/actions) и [GitLab CI](https://docs.gitlab.com/ci/).

## Шаг 1. Что проверять в CI

Минимальный набор проверок перед слиянием:

1. Установка зависимостей строго по lock-файлу.
2. Проверка типов: `tsc --noEmit`.
3. Линтер: `eslint . --max-warnings=0`.
4. Форматирование: `prettier --check .` или `biome ci .`.
5. Модульные и интеграционные тесты: `vitest run --coverage` или `jest --ci --coverage`.
6. Сборка: `npm run build` (или команда менеджера).
7. E2E: `npx playwright test` для критических сценариев.
8. Аудит зависимостей: `npm audit --audit-level=high` или `pnpm audit --audit-level high`.
9. Проверка соответствия версии Node.js: `.nvmrc`, `engines`, CI и `Dockerfile` должны совпадать.

Порядок от быстрого к медленному: типы и линтер падают раньше тестов и сборки. Независимые задачи запускай параллельно.

## Шаг 2. GitHub Actions

```yaml
name: ci

on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read

concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true

jobs:
  check:
    runs-on: ubuntu-latest
    timeout-minutes: 20
    strategy:
      fail-fast: false
      matrix:
        node-version: [22, 24]
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: ${{ matrix.node-version }}
          cache: npm
      - run: npm ci
      - run: npm run typecheck
      - run: npm run lint
      - run: npm run format:check
      - run: npm run test
      - run: npm run build
      - run: npm audit --audit-level=high

  e2e:
    runs-on: ubuntu-latest
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version-file: .nvmrc
          cache: npm
      - run: npm ci
      - run: npx playwright install --with-deps
      - run: npx playwright test
      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: playwright-report
          path: playwright-report/
          retention-days: 7
```

Правила:
- Версию Node.js бери из `.nvmrc` (`node-version-file`) или задавай матрицей по поддерживаемым веткам проекта. Сверяй актуальные мажорные версии действий в их репозиториях и при возможности закрепляй действие по SHA.
- `cache: npm | pnpm | yarn` в `setup-node` кэширует глобальный кэш менеджера. Для pnpm без Corepack установи менеджер явно (`pnpm/action-setup` с версией из `packageManager`) и включай `cache: pnpm` после установки pnpm.
- `permissions: contents: read` по умолчанию; расширяй только для задач публикации (`id-token: write` для provenance).
- `concurrency` отменяет устаревшие запуски в PR и экономит минуты.
- `timeout-minutes` защищает от зависших задач.
- `fail-fast: false` в матрице показывает все несовместимые версии Node.js, а не только первую.
- Артефакты отчётов и трассировок загружай с `if: always()`, иначе при падении тестов их не будет.
- Не используй `pull_request_target` с выполнением кода из PR: это раскрывает секреты.

## Шаг 3. GitLab CI

```yaml
stages: [check, test, build]

default:
  image: node:24-bookworm-slim
  cache:
    key:
      files: [package-lock.json]
    paths:
      - .npm/

variables:
  npm_config_cache: "$CI_PROJECT_DIR/.npm"

typecheck-and-lint:
  stage: check
  script:
    - npm ci --cache .npm --prefer-offline
    - npm run typecheck
    - npm run lint
    - npm run format:check

test:
  stage: test
  script:
    - npm ci --cache .npm --prefer-offline
    - npm run test
  artifacts:
    when: always
    paths: [coverage/]
    expire_in: 1 week

build:
  stage: build
  script:
    - npm ci --cache .npm --prefer-offline
    - npm run build
  artifacts:
    paths: [dist/]
```

- Образ Node.js должен совпадать с версией проекта. Для pnpm установи менеджер в `before_script` (или используй образ с pnpm) и запускай `pnpm install --frozen-lockfile`.
- Ключ кэша привязывай к lock-файлу (`key: files`), иначе кэш устареет или будет переиспользован между ветками с разными зависимостями.
- Для тяжёлых задач используй `rules` (запуск на MR и в основной ветке), `needs` (порядок без ожидания стадий) и `parallel: matrix` для матрицы версий.

## Шаг 4. Кэширование и ускорение

- Кэшируй только кэш менеджера пакетов (`.npm`, `~/.pnpm-store`, `.yarn/cache`), но не `node_modules`: установка по lock-файлу быстрая и воспроизводимая.
- Для монорепозиториев кэшируй результаты задач Turborepo или Nx по ключу, включающему исходники и lock-файл; удалённый кэш настраивай только на доверенном сервере.
- Разделяй быстрые и медленные проверки: типы и линтер — отдельными задачами, E2E — только там, где они нужны.
- Не кэшируй браузеры Playwright между разными версиями пакета без ключа по версии; в CI надёжнее `npx playwright install --with-deps`.

## Шаг 5. Секреты и публикация

- Секреты храни в секретах CI, а не в переменных репозитория в открытом виде. Не выводи их в логах, не передавай в сборку клиентского бандла.
- Токены реестра передавай только в задачи публикации; для npm используй OIDC и `npm publish --provenance --access public` с разрешением `id-token: write`.
- Публикацию пакетов запускай из основной ветки или тега через changesets (`changesets/action`) с проверкой версии и changelog.
- Проверяй, что PR из форков не получает секреты и права на запись.
- Автоматические обновления зависимостей (Dependabot, Renovate) должны проходить те же проверки, что и обычные PR.

## Шаг 6. Локальная воспроизводимость

- Одна команда в `package.json` должна повторять основные шаги CI:

```json
{
  "scripts": {
    "typecheck": "tsc --noEmit",
    "lint": "eslint . --max-warnings=0",
    "format:check": "prettier --check .",
    "test": "vitest run",
    "build": "vite build",
    "check": "npm run typecheck && npm run lint && npm run format:check && npm run test && npm run build"
  }
}
```

- Зафиксируй версию Node.js в `.nvmrc` и `engines.node`; в `Dockerfile` используй `ARG NODE_VERSION` и тот же тег образа, что и в CI.
- Проверь, что `npm ci` / `pnpm install --frozen-lockfile` проходит на чистом клоне: это ловит расхождение `package.json` и lock-файла до слияния.

## Чек-лист

- [ ] CI устанавливает зависимости по lock-файлу и проверяет типы, линтер, формат, тесты и сборку.
- [ ] Версия Node.js в CI совпадает с `.nvmrc`, `engines` и образом контейнера.
- [ ] Матрица версий покрывает все поддерживаемые ветки Node.js проекта.
- [ ] Кэш привязан к lock-файлу, `node_modules` не кэшируется.
- [ ] Отчёты и трассировки E2E сохраняются артефактами при любом исходе.
- [ ] Права задач минимальны, секреты недоступны PR из форков.
- [ ] Локальная команда `check` повторяет основные шаги CI.
