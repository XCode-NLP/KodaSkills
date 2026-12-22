# Пакетные менеджеры и зависимости

Руководство по детерминированной работе с npm, pnpm и yarn, обновлению зависимостей и защите цепочки поставок. Команды и настройки сверяй с официальной документацией: [docs.npmjs.com](https://docs.npmjs.com/cli/), [pnpm.io](https://pnpm.io/), [yarnpkg.com](https://yarnpkg.com/).

## Шаг 1. Определи пакетный менеджер

```sh
node -v
npm -v    # или pnpm -v / yarn -v
```

Признаки в проекте:
- поле `packageManager` в `package.json` — основной источник истины (например, `"pnpm@10.0.0"`);
- lock-файл: `package-lock.json` (npm), `pnpm-lock.yaml` (pnpm), `yarn.lock` (yarn), `bun.lock` (bun);
- `pnpm-workspace.yaml` — pnpm, `.yarnrc.yml` — Yarn Berry, `.npmrc` — npm и совместимые настройки;
- команды в `package.json` (`scripts`), `Dockerfile` и CI.

Не смешивай менеджеры в одном проекте: один lock-файл, один `packageManager`, одни команды локально и в CI.

> Corepack больше не поставляется вместе с Node.js начиная с версии 25. Если в проекте используется `packageManager`, включи Corepack отдельно или установи нужную версию менеджера явно и зафиксируй её в CI.

## Шаг 2. Воспроизводимая установка

| Менеджер | Установка по lock-файлу | Обычная установка |
|---|---|---|
| npm | `npm ci` | `npm install` |
| pnpm | `pnpm install --frozen-lockfile` | `pnpm install` |
| yarn (Berry) | `yarn install --immutable` | `yarn install` |
| yarn (Classic) | `yarn install --frozen-lockfile` | `yarn install` |

- В CI и при сборке образа используй только установку по lock-файлу. Она падает, если `package.json` и lock-файл разошлись.
- Для продакшена: `npm ci --omit=dev`, `pnpm install --frozen-lockfile --prod`, `yarn workspaces focus --production` (для Berry).
- Lock-файл приложений коммить. Для библиотек политику определяет репозиторий; если lock-файл коммитится, он тоже часть кода.
- Не правь lock-файл руками. Меняй `package.json` и пересоздавай lock-файл командой менеджера.
- Конфликты в lock-файле разрешай пересозданием (`git checkout --theirs` недопустим): удали lock-файл, установи зависимости нужной версией менеджера и проверь дифф.
- После установки проверь `git diff` lock-файла: неожиданные пакеты и смена реестра — повод остановиться.

## Шаг 3. npm

- Установка конкретной версии: `npm install --save-exact package@1.2.3`; без `--save-exact` записывается диапазон `^1.2.3`.
- Разделяй `dependencies` (нужны в рантайме) и `devDependencies` (сборка, тесты, линтеры). Не клади инструменты разработки в `dependencies`.
- Проверка дерева: `npm ls <package>`, `npm explain <package>`, `npm outdated`.
- Точечное обновление: `npm update <package>` или `npm install <package>@latest`; мажорные обновления делай отдельно и читай changelog.
- Переопределение транзитивной зависимости — `overrides` в корневом `package.json`:

```json
{
  "overrides": {
    "semver": "^7.6.0",
    "some-package": {
      "vulnerable-dependency": "2.1.4"
    }
  }
}
```

- После правки `overrides` пересоздай lock-файл и проверь, что нужная версия действительно выбрана (`npm ls <package>`).
- Защитная конфигурация `.npmrc` в корне репозитория:

```ini
engine-strict=true
ignore-scripts=true
save-exact=true
```

`ignore-scripts=true` отключает `preinstall`, `install` и `postinstall` у зависимостей. Если пакету действительно нужен скрипт сборки (нативные модули), разрешай его точечно и осознанно, а не отключай защиту целиком.

## Шаг 4. pnpm

- Установка: `pnpm install`, в CI — `pnpm install --frozen-lockfile`.
- Настройки проекта хранятся в `pnpm-workspace.yaml`, а не в `.npmrc` (из `.npmrc` pnpm читает только аутентификацию, реестры, TLS и прокси):

```yaml
packages:
  - "apps/*"
  - "packages/*"

overrides:
  "lodash@<4.17.21": "^4.17.21"

allowBuilds:
  esbuild: true
  core-js: false

minimumReleaseAge: 4320
```

- `allowBuilds` — белый и чёрный список пакетов, которым разрешено выполнять скрипты сборки. В актуальных версиях pnpm `strictDepBuilds` включён по умолчанию: установка падает с `ERR_PNPM_IGNORED_BUILDS`, если у зависимости есть нерассмотренный скрипт. Разбирай такие пакеты через `pnpm approve-builds` или вручную в `allowBuilds`.
- `minimumReleaseAge` (в минутах) задерживает установку только что опубликованных версий — защита от атак на свежие релизы.
- В старых версиях pnpm переопределения задавались в `package.json` (`pnpm.overrides`), а скрипты сборки — через `onlyBuiltDependencies`. Проверь версию pnpm и используй синтаксис своей ветки.
- Каталоги версий (`catalog` и `catalogs` в `pnpm-workspace.yaml`) помогают держать единые версии в монорепозитории:

```yaml
catalog:
  typescript: ^5.9.0
  vitest: ^3.2.0
```

В `package.json` пакета: `"typescript": "catalog:"`.

- Полезные команды: `pnpm why <package>`, `pnpm list --depth=0`, `pnpm outdated`, `pnpm update --interactive`, `pnpm --filter <package> run build`, `pnpm dlx <tool>@<version>`.

## Шаг 5. yarn

- Yarn Berry (версии 2+) настраивается через `.yarnrc.yml`; Yarn Classic (1.x) читает `.yarnrc` и `package.json`.
- В Berry установка в CI — `yarn install --immutable`. Проверь `nodeLinker`: `node-modules` совместим с большинством инструментов, `pnp` быстрее и строже, но требует поддержки в проекте.
- Переопределения транзитивных зависимостей — `resolutions` в `package.json`:

```json
{
  "resolutions": {
    "**/semver": "^7.6.0"
  }
}
```

- Полезные команды: `yarn up <package>@<version>`, `yarn why <package>`, `yarn dlx <tool>@<version>`, `yarn workspaces foreach -A run build`.
- `yarn audit` есть только в Classic; в Berry используй `yarn npm audit --all --recursive --severity moderate`.

## Шаг 6. Аудит зависимостей

```sh
npm audit --audit-level=high
npm audit --omit=dev --audit-level=high
npm audit signatures

pnpm audit --audit-level high
pnpm audit --prod
pnpm audit signatures

yarn npm audit --all --recursive --severity moderate
```

- `npm audit` без `--audit-level` падает при любой уязвимости; в CI задавай порог явно.
- `pnpm audit` по умолчанию печатает находки начиная с уровня `low` и падает при находках не ниже `--audit-level`; порог и исключения можно задать в `pnpm-workspace.yaml` (`audit.level`, `audit.ignore` со списком GHSA). Не игнорируй находку без ссылки на причину и срок пересмотра.
- `npm audit signatures` и `pnpm audit signatures` проверяют подписи реестра и аттестации provenance установленных пакетов. Это дополнительная проверка целостности, а не замена аудиту уязвимостей.
- `pnpm audit deprecations` и `pnpm audit engines` показывают устаревшие пакеты и несовместимость с версией Node.js.
- `npm audit fix --force` может поставить мажорные версии и сломать проект. Применяй только осознанно, после проверки тестами; лучше обновить конкретный пакет вручную.
- Не ограничивайся одним аудитом: сверяй находки с [GitHub Advisories](https://github.com/advisories) и [OSV](https://osv.dev).

## Шаг 7. Защита цепочки поставок

- **Скрипты установки.** `postinstall` и `preinstall` — частый вектор атаки. Включай `ignore-scripts=true` (npm), `allowBuilds` и `strictDepBuilds` (pnpm), проверяй новые пакеты, у которых появились скрипты.
- **Свежие версии.** Задержка установки через `minimumReleaseAge` (pnpm) и обновление через PR с проверкой тестами снижают риск подмены релиза.
- **Подмена имён.** Проверяй точное имя пакета при добавлении: опечатки (typosquatting), похожие имена, пакеты без репозитория и с одним релизом. Не устанавливай пакет по совету из чата или issue без проверки.
- **Dependency confusion.** Приватные пакеты используй в ограниченной области имён (`@company/...`) и настрой реестр по области в `.npmrc`: `@company:registry=https://registry.example.com/`. Токены реестра храни в переменных окружения или в секретах CI, не в репозитории.
- **Инструменты из сети.** Запускай `npx <tool>@<version>` и `pnpm dlx <tool>@<version>` с закреплённой версией; в CI не используй `@latest`.
- **Фиксация транзитивных версий.** Для устранения уязвимости в транзитивной зависимости используй `overrides`/`resolutions` и проверяй результат, а не редактируй `node_modules`.
- **Обновления.** Автоматизируй через Dependabot или Renovate: отдельные PR для патчей и мажоров, обязательный прогон тестов и аудита, группировка обновлений. Перед мажорным обновлением читай changelog и проверяй breaking changes.
- **Публикация.** Публикуй с `npm publish --provenance --access public` из CI с OIDC, чтобы потребители могли проверить происхождение пакета.
- **CI.** Используй `npm ci`, `pnpm install --frozen-lockfile`, `yarn install --immutable`, закрепляй действия GitHub Actions по SHA и выдавай `permissions` минимально.

## Чек-лист

- [ ] В проекте один менеджер пакетов, он зафиксирован в `packageManager` и lock-файле.
- [ ] CI и продакшен используют установку по lock-файлу, `node_modules` не коммитится.
- [ ] `engines.node` соответствует `.nvmrc`, CI и образу контейнера, включён `engine-strict`.
- [ ] Скрипты установки зависимостей отключены или разрешены точечно.
- [ ] Аудит зависимостей проходит в CI с заданным порогом, находки разобраны или явно приняты.
- [ ] Обновления зависимостей приходят через PR с тестами, lock-файл просмотрен в диффе.
- [ ] Приватные пакеты используют ограниченный реестр по области имён, токены не в репозитории.
