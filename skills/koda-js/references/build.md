# Сборка и инструменты

Руководство по сборке JS/TS-проектов: Vite, esbuild, webpack, компилятор TypeScript, карты исходников, переменные окружения и монорепозитории. Флаги и опции сверяй с официальной документацией: [vite.dev](https://vite.dev/), [esbuild.github.io](https://esbuild.github.io/), [webpack.js.org](https://webpack.js.org/), [typescriptlang.org/tsconfig](https://www.typescriptlang.org/tsconfig/).

## Шаг 1. Инвентаризация сборки

Проверь:
- `package.json` → `scripts` (`dev`, `build`, `preview`, `typecheck`), `type`, `exports`, `files`, `sideEffects`;
- конфиги: `vite.config.ts`, `esbuild.config.*`, `webpack.config.*`, `tsconfig*.json`, `turbo.json`, `nx.json`;
- `Dockerfile` и CI — какие команды и какой `NODE_ENV` используются при сборке;
- существующие версии инструментов: `npx vite --version`, `npx esbuild --version`, `npx tsc -v`.

Если конфиг уже есть, адаптируй его, а не переписывай с нуля.

## Шаг 2. Vite

- Команды: `vite` (разработка), `vite build`, `vite preview` (локальная проверка собранного бандла), `vite build --mode staging`.
- Типовой `vite.config.ts`:

```ts
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
    plugins: [react()],
    base: "/app/",
    server: {
        port: 5173,
        proxy: {
            "/api": "http://localhost:3000",
        },
    },
    build: {
        target: "es2022",
        sourcemap: true,
        rollupOptions: {
            output: {
                manualChunks: {
                    vendor: ["react", "react-dom"],
                },
            },
        },
    },
});
```

- Переменные окружения:
    - доступны только с префиксом `VITE_` (или своим `envPrefix`), остальные не попадают в клиентский бандл;
    - в коде читаются через `import.meta.env.VITE_API_URL`, встроенные константы — `MODE`, `DEV`, `PROD`, `BASE_URL`, `SSR`;
    - все значения — строки, приводи типы явно (`Number(import.meta.env.VITE_PORT)`);
    - файлы `.env`, `.env.local`, `.env.[mode]`, `.env.[mode].local`: файл режима приоритетнее общего, реальное окружение приоритетнее всех файлов;
    - значения подставляются на этапе сборки, поэтому `VITE_*` и `NEXT_PUBLIC_*` не место для секретов;
    - типизируй переменные в `src/vite-env.d.ts` через расширение `ImportMetaEnv`, без `import` в этом файле.
- В `vite.config.ts` для чтения переменных без префикса используй `loadEnv(mode, process.cwd(), "")`; не передавай секреты в клиентский бандл через `define`.
- `build.sourcemap`: `true` для отладки, `hidden` для загрузки в систему сбора ошибок, `false` для продакшена, если карты не нужны.
- `resolve.alias` должен совпадать с `paths` в `tsconfig.json`, иначе IDE и сборщик будут видеть разные пути.
- Статические ресурсы из `public/` копируются как есть; импортированные из кода — хешируются и попадают в `assets/`.
- Проверяй результат через `vite build` и `vite preview`, а не только через dev-сервер.

## Шаг 3. esbuild

- Сборка сервиса или библиотеки из TypeScript:

```sh
esbuild src/index.ts \
  --bundle \
  --platform=node \
  --format=esm \
  --target=node24 \
  --outfile=dist/index.js \
  --sourcemap \
  --minify \
  --external:pg-native \
  --metafile=dist/meta.json
```

- `--external:<пакет>` оставляй для нативных модулей и пакетов, которые должны ставиться из `node_modules`; всё остальное вшивается в бандл.
- `--platform=node` включает условия экспорта для Node.js, `--platform=browser` — для браузера; для ESM-библиотеки используй `--format=esm`.
- Для разработки используй `context()` с `watch()` из JS API или `node --watch` вместе с type stripping; `esbuild --watch` пересобирает, но не перезапускает процесс.
- `--metafile` сохраняет карту бандла: по ней можно оценить размеры модулей без дополнительных инструментов.
- `--define:process.env.NODE_ENV=\"production\"` подставляет константы на этапе сборки; не подставляй через `--define` секреты.
- esbuild не проверяет типы. Проверка типов — отдельным `tsc --noEmit`.

## Шаг 4. webpack

- Используй webpack, только если проект уже на нём или нужен его плагин. Для нового проекта предпочти Vite или esbuild.
- Ключевые опции: `mode: "production"`, `devtool: "source-map"` (или `"hidden-source-map"`), `optimization.splitChunks`, `resolve.extensions` и `resolve.alias` в соответствии с `tsconfig.json`.
- `DefinePlugin` заменяет `process.env.*` на этапе сборки. Не передавай в него секреты, если бандл клиентский.
- Для анализа бандла подключай `webpack-bundle-analyzer` и запускай его отдельным скриптом, а не в обычной сборке.
- Загрузчики и плагины обновляй вместе с мажорной версией webpack; проверяй совместимость по документации плагина.

## Шаг 5. Компилятор TypeScript

- Проверка типов: `tsc --noEmit`. В CI это отдельный шаг, а не часть сборки бандла.
- Сборка библиотеки или сервера без бандлера:

```json
{
  "extends": "./tsconfig.json",
  "compilerOptions": {
    "noEmit": false,
    "outDir": "dist",
    "rootDir": "src",
    "module": "nodenext",
    "moduleResolution": "nodenext",
    "declaration": true,
    "declarationMap": true,
    "sourceMap": true
  },
  "include": ["src"]
}
```

Команда: `tsc -p tsconfig.build.json`.

- В `tsconfig.build.json` исключай тесты (`exclude: ["**/*.test.ts"]`), иначе они попадут в `dist`.
- Если в исходниках импорты с `.ts`, включи `rewriteRelativeImportExtensions`, чтобы компилятор переписал расширения на `.js`.
- В монорепозитории используй `references` и `tsc -b`: компилятор собирает пакеты в правильном порядке и кэширует результаты.
- `tsc --showConfig` показывает итоговую конфигурацию с учётом `extends` — полезно при разборе расхождений.

## Шаг 6. Карты исходников

- В разработке — полные карты (`sourcemap: true`), в продакшене — `hidden` или выключенные, если карты содержат исходный код.
- Не раздавай публично карты с исходниками закрытого кода: загружай их в систему сбора ошибок (Sentry и подобные) и закрывай доступ.
- Для Node.js включай `--enable-source-maps` или `NODE_OPTIONS=--enable-source-maps`, чтобы стектрейсы указывали на исходные файлы.
- Проверь, что карты не содержат секретов, попавших в код через `define` или переменные окружения.

## Шаг 7. Монорепозитории

- **Workspaces.** npm и yarn используют поле `workspaces` в корневом `package.json`; pnpm — `packages` в `pnpm-workspace.yaml` (поле `workspaces` в `package.json` pnpm не читает).
- Внутренние зависимости связывай протоколом `workspace:*` (pnpm, yarn) или относительными путями, а не версиями из реестра.
- Единые версии зависимостей держи в корне или в `catalog`/`catalogs` pnpm; не дублируй разные версии React или TypeScript в пакетах без причины.
- **Turborepo.** `turbo.json` описывает задачи и их зависимости:

```json
{
  "tasks": {
    "build": {
      "dependsOn": ["^build"],
      "outputs": ["dist/**"]
    },
    "test": {
      "dependsOn": ["build"],
      "outputs": ["coverage/**"]
    },
    "lint": {},
    "typecheck": {}
  }
}
```

Запуск: `turbo run build test lint --filter=...`. Указывай `outputs` для кэширования и не включай в них секреты и временные файлы. Удалённый кэш настраивай только с доверенным сервером.

- **Nx** используй, если он уже настроен в проекте; не добавляй второй оркестратор задач.
- **Версионирование и публикация.** Changesets: `changeset` (описание изменения), `changeset version` (подъём версий и changelog), `changeset publish`. Не публикуй пакеты вручную из рабочей машины.
- Зависимости между пакетами проверяй через граф (`pnpm why`, `turbo run ... --graph`), чтобы не появлялись циклы.

## Шаг 8. Публикация пакета

- Задай `exports` с условиями (`import`, `require`, `types`), чтобы потребители получали нужный формат и типы.
- Поле `files` ограничивает содержимое пакета: публикуй только `dist`, типы и документацию. Проверь состав через `npm pack --dry-run`.
- `sideEffects: false` (или перечень файлов с побочными эффектами) включает tree-shaking у потребителей.
- `"type": "module"` для ESM-пакета; для двойной поддержки собирай ESM и CJS отдельно и проверяй оба входа.
- Указывай `engines`, `license`, `repository` и `publishConfig` (`access`, `provenance`).
- Перед публикацией прогоняй `npm pack --dry-run` и проверяй, что в пакет не попали `.env`, тесты, карты исходников с секретами и `node_modules`.

## Чек-лист

- [ ] Команды `dev`, `build`, `typecheck` из `package.json` работают и совпадают с CI.
- [ ] Сборка проверена через `vite preview` или запуск собранного бандла, а не только в dev-режиме.
- [ ] `import.meta.env` типизированы, секретов в `VITE_*` и `define` нет.
- [ ] `resolve.alias` и `paths` в `tsconfig` согласованы.
- [ ] Карты исходников не раздаются публично с закрытым кодом.
- [ ] В монорепозитории единые версии зависимостей, задачи кэшируются, пакеты публикуются через changesets.
- [ ] Состав публикуемого пакета проверен через `npm pack --dry-run`.
