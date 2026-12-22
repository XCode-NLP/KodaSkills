# Качество кода: ESLint, Prettier, Biome и проверка типов

Руководство по настройке статического анализа, форматирования и проверки типов в JS/TS-проекте. Документацию инструментов смотри на [eslint.org](https://eslint.org/docs/latest/), [prettier.io](https://prettier.io/docs/), [biomejs.dev](https://biomejs.dev/), [typescript-eslint.io](https://typescript-eslint.io/).

## Шаг 1. Инвентаризация

Прежде чем устанавливать пакеты или создавать конфиги, проверь, что уже есть:

1. `package.json` → `scripts` (`lint`, `format`, `typecheck`, `check`), `devDependencies`, версия `typescript`, `eslint`, `prettier`, `@biomejs/biome`.
2. Файлы конфигурации:
    - `eslint.config.js`, `eslint.config.mjs`, `eslint.config.ts`;
    - `.eslintrc`, `.eslintrc.*` (устаревший формат, ESLint 9+ использует flat config);
    - `.prettierrc`, `.prettierrc.json`, `prettier.config.*`, `.prettierignore`;
    - `biome.json`, `biome.jsonc`;
    - `tsconfig.json`, `tsconfig.*.json`.
3. CI: какие проверки уже запускаются и с какими флагами.
4. Pre-commit: `husky`, `lint-staged`, `lefthook`, `.githooks`.

Если конфиг существует, адаптируй его. Не заменяй ESLint на Biome и обратно без запроса пользователя. Не запускай автоисправления (`--fix`, `--write`, `biome check --write`) при проверке, если пользователь не просил менять файлы.

## Шаг 2. ESLint flat config

- В ESLint 9+ конфигурация — массив объектов в `eslint.config.js` (или `.mjs`), а не `.eslintrc`.
- Используй `defineConfig` и `globalIgnores` из `eslint/config`; для TypeScript — пакет `typescript-eslint`.

```js
import { defineConfig, globalIgnores } from "eslint/config";
import js from "@eslint/js";
import tseslint from "typescript-eslint";
import reactHooks from "eslint-plugin-react-hooks";
import prettier from "eslint-config-prettier";

export default defineConfig([
    globalIgnores(["dist", "coverage", "node_modules", "playwright-report"]),
    js.configs.recommended,
    ...tseslint.configs.recommendedTypeChecked,
    {
        files: ["**/*.{ts,tsx}"],
        languageOptions: {
            parserOptions: {
                projectService: true,
                tsconfigRootDir: import.meta.dirname,
            },
        },
        plugins: {
            "react-hooks": reactHooks,
        },
        rules: {
            "@typescript-eslint/no-explicit-any": "error",
            "@typescript-eslint/no-floating-promises": "error",
            "@typescript-eslint/no-misused-promises": "error",
            "@typescript-eslint/consistent-type-imports": "error",
            "react-hooks/rules-of-hooks": "error",
            "react-hooks/exhaustive-deps": "warn",
            eqeqeq: ["error", "always"],
            "prefer-const": "error",
            "no-console": ["warn", { allow: ["warn", "error"] }],
        },
        linterOptions: {
            reportUnusedDisableDirectives: "error",
        },
    },
    prettier,
]);
```

- Правила с проверкой типов (`recommendedTypeChecked`) требуют `parserOptions.projectService` (или `project`) и медленнее обычных, зато ловят `no-floating-promises`, `no-misused-promises`, `no-unsafe-*`. Запускай их в CI, а не в каждом сохранении файла.
- Для React добавляй `eslint-plugin-react-hooks`; правила хуков и их обоснование смотри в навыке `react-hooks-discipline`. Для Vue — `eslint-plugin-vue`, для Svelte — `eslint-plugin-svelte`.
- `reportUnusedDisableDirectives` не даёт копить мёртвые `eslint-disable`. Подавляй правило точечно (`eslint-disable-next-line <rule> -- причина`), а не блоком на весь файл.
- `eslint-config-prettier` ставь последним, чтобы отключить правила стиля, конфликтующие с Prettier. Не используй `eslint-plugin-prettier` как линтер: он замедляет проверку.
- Команды: `eslint . --max-warnings=0` в CI, `eslint . --cache` локально, `eslint . --fix` только по запросу.

## Шаг 3. Prettier

- Конфигурация — `.prettierrc` (или `prettier.config.*`) и `.prettierignore`.
- Минимальный `.prettierrc`:

```json
{
  "semi": true,
  "singleQuote": false,
  "trailingComma": "all",
  "printWidth": 100,
  "tabWidth": 4
}
```

- `tabWidth` должен совпадать с принятым в проекте стилем; если в репозитории `.editorconfig`, Prettier его учитывает.
- В `.prettierignore` добавь `dist`, `coverage`, `node_modules`, `pnpm-lock.yaml`, `package-lock.json`, `yarn.lock`, сгенерированные файлы.
- Команды: `prettier --check .` в CI, `prettier --write .` только по запросу. Не форматируй чужие файлы в рамках несвязанной задачи — это раздувает дифф.
- Не смешивай Prettier и Biome для одних и тех же файлов: выбери один форматтер.

## Шаг 4. Biome

- Biome заменяет одновременно линтер и форматтер, написан на Rust и быстрее ESLint на больших проектах. Конфигурация — `biome.json` или `biome.jsonc`.
- Команды: `biome check .` (линт + формат + импорты), `biome check --write .` (исправление, только по запросу), `biome ci .` (режим CI без записи), `biome lint`, `biome format`.
- Типовой `biome.json`:

```json
{
  "$schema": "https://biomejs.dev/schemas/latest/schema.json",
  "files": {
    "includes": ["src/**", "tests/**", "!**/dist", "!**/coverage"]
  },
  "formatter": {
    "enabled": true,
    "indentStyle": "space",
    "indentWidth": 4,
    "lineWidth": 100
  },
  "linter": {
    "enabled": true,
    "rules": {
      "recommended": true,
      "suspicious": {
        "noExplicitAny": "error"
      }
    }
  },
  "assist": {
    "actions": {
      "source": {
        "organizeImports": "on"
      }
    }
  }
}
```

- Biome не выполняет проверки с информацией о типах, как `typescript-eslint` с `projectService`. Если проект полагается на `no-floating-promises` и `no-misused-promises`, оставляй ESLint для этих правил или комбинируй инструменты осознанно.
- Переход с ESLint и Prettier: `biome migrate eslint` и `biome migrate prettier` переносят настройки, но результат проверяй вручную.
- Не подключай оба линтера к одному набору файлов: дублирующиеся правила дают разный результат и путают разработчиков.

## Шаг 5. Строгий TypeScript и проверка типов

- `strict: true` обязателен. Дополнительно включай `noUncheckedIndexedAccess`, `noImplicitOverride`, `noFallthroughCasesInSwitch`, `verbatimModuleSyntax`, `isolatedModules` (см. [JS и TypeScript](javascript-typescript.md)).
- `noUnusedLocals` и `noUnusedParameters` полезны, но если их уже проверяет ESLint, не дублируй: включи в одном месте.
- Проверка типов — отдельный шаг: `tsc --noEmit` (или `tsc -b --noEmit` в монорепозитории с references).
- Не понижай `strict` и не отключай проверку файлов через `exclude`, чтобы «прошло». Для старого кода используй `@ts-expect-error` с комментарием или поэтапное включение строгих опций.
- `@ts-ignore` запрещён: он скрывает ошибку даже после её исправления. Замена — `@ts-expect-error` с причиной.
- Для библиотек и пакетов проверяй декларации: `tsc -p tsconfig.build.json --emitDeclarationOnly` и публикацию типов вместе с кодом.
- В монорепозитории проверяй каждый пакет своей задачей (`turbo run typecheck`), а не только корень.

## Шаг 6. Единая команда проверки и pre-commit

- Добавь в `package.json` одну команду, которая повторяет CI:

```json
{
  "scripts": {
    "typecheck": "tsc --noEmit",
    "lint": "eslint . --max-warnings=0",
    "format:check": "prettier --check .",
    "test": "vitest run",
    "check": "npm run typecheck && npm run lint && npm run format:check && npm run test"
  }
}
```

- Для pnpm и yarn используй соответствующий запуск (`pnpm run ...`, `yarn ...`); в скриптах не смешивай менеджеры.
- Pre-commit через `lint-staged` или `lefthook` запускай только по изменённым файлам и только быстрые проверки (формат, линт без типов). Проверку типов и тесты оставь CI.
- Хуки не должны блокировать работу при отсутствии зависимостей: предусмотри понятное сообщение и установку через `prepare` или отдельную команду.

## Чек-лист

- [ ] Существующие конфиги и скрипты проекта изучены и сохранены.
- [ ] Один линтер и один форматтер на проект, правила не конфликтуют.
- [ ] ESLint работает на flat config, `--max-warnings=0`, неиспользуемые `eslint-disable` подсвечиваются.
- [ ] `strict` включён, `tsc --noEmit` проходит без ошибок, `@ts-ignore` отсутствует.
- [ ] Форматтер не переформатирует файлы вне задачи.
- [ ] Единая команда `check` локально повторяет шаги CI.
