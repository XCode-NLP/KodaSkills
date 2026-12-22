---
name: koda-js
description: "Используй при разработке, рефакторинге, сборке, тестировании и проверке проектов на JavaScript и TypeScript: Node.js, npm, pnpm и yarn, Vite и esbuild, ESLint и Prettier, Vitest и Playwright, React, Vue, Svelte и React Native, а также при аудите безопасности JS/TS-приложений."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [javascript, typescript, nodejs, npm, безопасность]
---

# Разработка на JavaScript и TypeScript

Сначала определи окружение проекта, не полагаясь на память:

```sh
node -v
npm -v    # или pnpm -v / yarn -v
```

Проверь `package.json` (`engines`, `packageManager`, `type`), `.nvmrc` или `.node-version`, lock-файл (`package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`), `pnpm-workspace.yaml`, `.npmrc`, `.yarnrc.yml` и матрицу CI. Актуальные ветки Node.js и сроки их поддержки сверяй с [графиком релизов](https://nodejs.org/en/about/previous-releases): не опирайся на номер версии из навыка. Используй только тот синтаксис и API, которые поддерживает версия проекта. Загружай только материалы по задаче.

## JavaScript и TypeScript

Открой [руководство по JS и TypeScript](references/javascript-typescript.md): ESM и CommonJS, `tsconfig` со `strict`, типы вместо `any`, `unknown` и валидация внешних данных, async/await, ошибки, `AbortController`, `structuredClone`, неизменяемость. Включай `strict` и проверяй типы через `tsc --noEmit`.

## Node.js

[Руководство по Node.js](references/nodejs.md) покрывает LTS-версии, импорты с префиксом `node:`, конфигурацию через `process.env`, потоки, `worker_threads`, плавное завершение, диагностику через `node --inspect`, `--cpu-prof` и `--prof`.

## Пакетные менеджеры

В [руководстве по пакетам](references/packages.md) — npm, pnpm и yarn, lock-файлы, `overrides` и `resolutions`, `engines`, `packageManager`, аудит зависимостей, обновления и защита цепочки поставок. Используй воспроизводимую установку проекта (`npm ci`, `pnpm install --frozen-lockfile`, `yarn install --immutable`) и не правь lock-файл вручную.

## Сборка и инструменты

[Сборка](references/build.md): Vite, esbuild, webpack, `tsc`, карты исходников, `import.meta.env`, монорепозитории с workspaces и Turborepo. Готовые конфигурации — в [примерах](references/configs.md).

## Качество кода

В [руководстве по качеству](references/quality.md) — ESLint flat config, Prettier и Biome, строгий TypeScript, проверка типов в CI. Сначала проверь существующие конфиги и команды проекта, не перезаписывай их вслепую и не запускай автоисправления без запроса на изменение файлов.

## Тестирование

[Тестирование](references/testing.md): Vitest и Jest, Testing Library, Playwright для E2E, покрытие и `node --test`. Пиши детерминированные тесты поведения, а не реализации.

## Фронтенд и мобильная разработка

[Фреймворки](references/frameworks.md) — краткие правила по React (включая серверные компоненты и Suspense), Vue, Svelte и React Native. Дисциплину хуков React ищи в навыке `react-hooks-discipline`, тонкости Vue 3 Composition API — в `vue3-composition`, серверный NestJS — в `nestjs`. Производительность смотри в [руководстве](references/performance.md): анализ бандла, разделение кода, Core Web Vitals, кэширование.

## Безопасность и аудит

Следуй [порядку аудита безопасности](references/security-audit.md). По умолчанию работай в режиме чтения и отчёта. Проверяй XSS и `dangerouslySetInnerHTML`, CSP, CSRF, SSRF, prototype pollution, `eval`, секреты в `VITE_*` и `NEXT_PUBLIC_*`, инъекции и цепочку поставок. Актуальные уязвимости сверяй по [GitHub Advisories](https://github.com/advisories), [NVD](https://nvd.nist.gov/), [OSV](https://osv.dev), [OWASP](https://owasp.org/) и `npm audit` / `pnpm audit`, а не по фиксированным перечням.

## Непрерывная интеграция

[CI](references/ci.md): GitHub Actions и GitLab CI, матрица Node.js, кэширование, проверки типов, линтинг, тесты, сборка и аудит зависимостей перед слиянием.

## Проверка результата

Запусти `tsc --noEmit`, линтер, тесты и сборку проекта. В отчёте отделяй ошибки от рекомендаций, перечисли затронутые файлы и проверки, которые выполнить не удалось.
