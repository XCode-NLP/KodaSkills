# Тестирование JS/TS-проектов

Руководство по модульному, интеграционному и E2E-тестированию: Vitest, Jest, встроенный `node --test`, Testing Library, Playwright и покрытие. Документацию инструментов сверяй с [vitest.dev](https://vitest.dev/), [jestjs.io](https://jestjs.io/), [nodejs.org/api/test.html](https://nodejs.org/api/test.html), [testing-library.com](https://testing-library.com/), [playwright.dev](https://playwright.dev/).

## Шаг 1. Определи стек тестирования

Проверь:
- `package.json` → `scripts.test`, `devDependencies` (`vitest`, `jest`, `@playwright/test`, `@testing-library/*`, `msw`);
- конфиги: `vitest.config.ts`, `vite.config.ts` (секция `test`), `jest.config.*`, `playwright.config.ts`;
- существующие тесты и их расположение (`*.test.ts`, `*.spec.ts`, `__tests__/`, `e2e/`);
- CI: какие тесты и с какими флагами запускаются.

Не добавляй второй тест-раннер, если в проекте уже есть рабочий. Используй команды проекта.

## Шаг 2. Что и как тестировать

- Тестируй поведение и контракты, а не внутреннее устройство: публичные функции, HTTP-обработчики, компоненты через DOM и действия пользователя.
- Пирамида: много быстрых модульных тестов на логику, интеграционные на модули и API, немного E2E на критические сценарии.
- Тест должен быть детерминированным: без реальной сети, реального времени и зависимости от порядка запуска. Внешние сервисы подменяй (`vi.mock`, `msw`, `page.route`), время — фейковыми таймерами.
- Не используй `sleep` для ожидания. В Vitest и Jest — `waitFor`/`findBy*`, в Playwright — встроенные автопроверки локаторов.
- Один тест — одна причина падения. Название описывает сценарий: «возвращает 401, если токен истёк».
- Для регрессий на баги добавляй тест, который воспроизводит баг до исправления.

## Шаг 3. Vitest

- Команды: `vitest` (watch), `vitest run` (один прогон, для CI), `vitest run --coverage`, `vitest --ui`, `vitest run --shard=1/3`.
- Конфигурация в `vitest.config.ts` (или секция `test` в `vite.config.ts`):

```ts
import { defineConfig } from "vitest/config";

export default defineConfig({
    test: {
        environment: "node",
        include: ["src/**/*.test.ts"],
        setupFiles: ["./src/test/setup.ts"],
        coverage: {
            provider: "v8",
            include: ["src/**/*.{ts,tsx}"],
            thresholds: {
                lines: 70,
                branches: 60,
                functions: 70,
            },
        },
    },
});
```

- `environment`: `node` для серверного кода и утилит, `jsdom` или `happy-dom` для компонентов и DOM.
- Для монорепозитория и разных окружений используй `test.projects` (заменяет `workspace`, который устарел начиная с Vitest 3.2) и `defineProject` в конфиге проекта. Запуск одного проекта: `vitest run --project unit`.
- Моки: `vi.fn()`, `vi.spyOn()`, `vi.mock("./module", () => ({ ... }))`. Не мокай то, что тестируешь; для HTTP — `msw` или подмена `fetch`.
- Таймеры: `vi.useFakeTimers()`, `vi.advanceTimersByTime()`, `vi.useRealTimers()` в `afterEach`.
- Параметризованные тесты: `test.each([...])("...", (input, expected) => { ... })`.
- Снапшоты (`toMatchSnapshot`, `toMatchInlineSnapshot`) применяй для стабильных сериализуемых структур, а не вместо явных проверок. Обновление снапшотов (`-u`) — только осознанно, с просмотром диффа.
- Для тестов в браузере есть режим `@vitest/browser`; используй его, если нужны настоящие DOM-API и CSS.

## Шаг 4. Jest

- Команды: `jest --ci --coverage`, `jest --watch`, `jest --runInBand` (если тесты конфликтуют за общие ресурсы), `jest path/to/file.test.ts`.
- Конфигурация в `jest.config.ts` или `jest.config.js`; для TypeScript обычно `ts-jest` или `@swc/jest`.
- `testEnvironment: "node"` для серверного кода, `"jsdom"` для компонентов (пакет `jest-environment-jsdom`).
- Нативный ESM в Jest требует запуска с `--experimental-vm-modules` и аккуратной настройки `transform`. Для нового проекта на ESM предпочтительнее Vitest.
- Моки: `jest.fn()`, `jest.spyOn()`, `jest.mock()`. Сброс состояния между тестами: `clearMocks`, `restoreMocks` в конфиге или явно в `afterEach`.
- Для миграции на Vitest начни с совместимого синтаксиса `describe`/`it`/`expect`; глобальные API включай через `globals: true` только если проект к ним привык.

## Шаг 5. Встроенный тест-раннер Node.js

- Для библиотек и сервисов без дополнительных зависимостей подходит `node --test`:

```ts
import test from "node:test";
import assert from "node:assert/strict";
import { parseUser } from "./user.ts";

test("parseUser отклоняет пустой id", () => {
    assert.throws(() => parseUser({ id: "" }), /id/);
});
```

- Доступны `test`, `describe`, `it`, `before`, `after`, `beforeEach`, `afterEach`, моки из `node:test` (`mock.fn`, `mock.method`), вложенные подтесты `t.test()`.
- Полезные флаги: `--test-name-pattern`, `--test-reporter=spec|tap|junit`, `--test-shard`, `--test-timeout`, `--test-forbid-only` (в актуальных версиях), покрытие через `--experimental-test-coverage` и пороги `--test-coverage-lines` и другие `--test-coverage-*`.
- Часть флагов покрытия помечена как экспериментальная; сверяй статус в документации и на матрице версий проекта.

## Шаг 6. Testing Library

- Для React: `@testing-library/react` вместе с `@testing-library/user-event` и `@testing-library/jest-dom` (или матчерами для Vitest из того же пакета).
- Запрашивай элементы по роли и доступному имени, а не по классам и структуре: `screen.getByRole("button", { name: "Сохранить" })`, `getByLabelText`, `getByText`.
- `getBy*` — элемент есть сразу; `queryBy*` — для проверки отсутствия; `findBy*` — для асинхронного появления.
- Взаимодействуй через `userEvent.setup()` и `await user.click(...)`, а не через `fireEvent`, когда доступен `userEvent`.
- Проверяй то, что видит пользователь (текст, доступность, состояние формы), а не внутренние состояния и хуки.
- `rerender` и `cleanup` обычно не нужны: Testing Library автоматически очищает DOM между тестами при правильной настройке `setupFiles`.
- Для Vue и Svelte используй соответствующие пакеты Testing Library с теми же принципами.

## Шаг 7. Playwright (E2E)

- Установка браузеров: `npx playwright install --with-deps` (в CI — обязательно).
- Конфигурация `playwright.config.ts`:

```ts
import { defineConfig, devices } from "@playwright/test";

export default defineConfig({
    testDir: "./e2e",
    retries: process.env.CI ? 2 : 0,
    forbidOnly: !!process.env.CI,
    reporter: process.env.CI ? [["github"], ["html", { open: "never" }]] : "list",
    use: {
        baseURL: "http://localhost:5173",
        trace: "on-first-retry",
        screenshot: "only-on-failure",
    },
    projects: [
        { name: "chromium", use: { ...devices["Desktop Chrome"] } },
        { name: "mobile", use: { ...devices["Pixel 7"] } },
    ],
    webServer: {
        command: "npm run preview -- --port 5173",
        url: "http://localhost:5173",
        reuseExistingServer: !process.env.CI,
    },
});
```

- Команды: `npx playwright test`, `npx playwright test --ui`, `npx playwright test --debug`, `npx playwright test --project=chromium`, `npx playwright test --shard=1/3`, `npx playwright test --last-failed`, `npx playwright show-report`.
- Локаторы: `page.getByRole`, `getByLabel`, `getByPlaceholder`, `getByText`, `getByTestId`. Не используй хрупкие CSS- и XPath-селекторы, привязанные к вёрстке.
- Playwright автоматически ждёт появления элемента и готовности действия — явные `waitForTimeout` не нужны и вредны.
- Подменяй сеть через `page.route("**/api/**", route => route.fulfill({ ... }))`; для авторизации переиспользуй `storageState`, а не проходи форму в каждом тесте.
- В CI сохраняй `trace` и отчёт как артефакты при падении (`if: always()`), чтобы разбор не требовал повторного прогона.

## Шаг 8. Покрытие

- Покрытие — индикатор слепых зон, а не самоцель. Не гонись за 100 % и не пиши тесты без проверок ради процента.
- Включай в отчёт только исходный код: `coverage.include` с `src/**`, исключения для сгенерированных файлов, миграций, типов.
- Пороги задавай по факту текущего состояния и повышай постепенно. Порог не должен ломать сборку из-за одной незначительной ветки.
- Для неточных мест используй точечные комментарии игнорирования: `/* v8 ignore next -- @preserve */` или `/* istanbul ignore next -- @preserve */`. Комментарий `@preserve` нужен, чтобы транспилятор esbuild не удалил подсказку.
- В CI публикуй отчёт (`lcov`, `html`) артефактом или отправляй в систему анализа покрытия.

## Чек-лист

- [ ] Используется тест-раннер проекта, команды совпадают с CI.
- [ ] Тесты детерминированы, без реальной сети, `sleep` и зависимости от порядка.
- [ ] Для компонентов проверяется поведение через роли и действия пользователя.
- [ ] E2E покрывают критические сценарии, есть `webServer`, трассировки и отчёты в CI.
- [ ] Моки и фейковые таймеры сбрасываются между тестами.
- [ ] Пороги покрытия заданы осознанно, отчёт содержит только исходный код.
