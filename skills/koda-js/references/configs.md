# Примеры конфигураций

Готовые отправные точки для JS/TS-проекта. Адаптируй их под существующий проект и версии инструментов, а не копируй вслепую. Если конфиг в проекте уже есть, меняй его точечно.

## `tsconfig.json` для приложения со сборщиком

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "lib": ["ES2023", "DOM", "DOM.Iterable"],
    "module": "preserve",
    "moduleResolution": "bundler",
    "jsx": "react-jsx",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "verbatimModuleSyntax": true,
    "isolatedModules": true,
    "skipLibCheck": true,
    "noEmit": true,
    "paths": {
      "@/*": ["./src/*"]
    }
  },
  "include": ["src", "vite.config.ts"]
}
```

`paths` должны совпадать с `resolve.alias` в `vite.config.ts` или `webpack.config.js`.

## `tsconfig.build.json` для Node.js-сервиса или библиотеки

```json
{
  "extends": "./tsconfig.json",
  "compilerOptions": {
    "lib": ["ES2023"],
    "module": "nodenext",
    "moduleResolution": "nodenext",
    "noEmit": false,
    "outDir": "dist",
    "rootDir": "src",
    "declaration": true,
    "declarationMap": true,
    "sourceMap": true,
    "types": ["node"]
  },
  "include": ["src"],
  "exclude": ["**/*.test.ts", "**/*.spec.ts"]
}
```

Запуск: `tsc -p tsconfig.build.json`, проверка типов: `tsc --noEmit`.

## `eslint.config.mjs` (flat config)

```js
import { defineConfig, globalIgnores } from "eslint/config";
import js from "@eslint/js";
import tseslint from "typescript-eslint";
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
        rules: {
            "@typescript-eslint/no-explicit-any": "error",
            "@typescript-eslint/no-floating-promises": "error",
            "@typescript-eslint/no-misused-promises": "error",
            "@typescript-eslint/consistent-type-imports": "error",
            eqeqeq: ["error", "always"],
            "prefer-const": "error",
        },
        linterOptions: {
            reportUnusedDisableDirectives: "error",
        },
    },
    prettier,
]);
```

Для React добавь `eslint-plugin-react-hooks` и правила `react-hooks/rules-of-hooks` и `react-hooks/exhaustive-deps` (см. навык `react-hooks-discipline`).

## `.prettierrc` и `.prettierignore`

```json
{
  "semi": true,
  "singleQuote": false,
  "trailingComma": "all",
  "printWidth": 100,
  "tabWidth": 4
}
```

```text
dist/
coverage/
node_modules/
playwright-report/
pnpm-lock.yaml
package-lock.json
yarn.lock
```

## `biome.json` (альтернатива ESLint и Prettier)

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
  }
}
```

Не используй Biome и ESLint с Prettier одновременно для одних и тех же файлов.

## `vitest.config.ts`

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
            reporter: ["text", "lcov"],
            thresholds: {
                lines: 70,
                branches: 60,
                functions: 70,
            },
        },
    },
});
```

Для компонентов укажи `environment: "jsdom"` и подключи `@testing-library/jest-dom` в `setupFiles`. Для монорепозитория используй `test.projects` и `defineProject` в конфигах пакетов.

## `playwright.config.ts`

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

## `.npmrc`

```ini
engine-strict=true
ignore-scripts=true
save-exact=true
# Приватный реестр по области имён (токен — в переменной окружения, не здесь)
# @company:registry=https://registry.example.com/
```

## `pnpm-workspace.yaml`

```yaml
packages:
  - "apps/*"
  - "packages/*"

overrides:
  "lodash@<4.17.21": "^4.17.21"

allowBuilds:
  esbuild: true

minimumReleaseAge: 4320

audit:
  level: high
```

Синтаксис настроек pnpm зависит от мажорной версии: в старых версиях переопределения жили в `package.json` (`pnpm.overrides`), а скрипты сборки — в `onlyBuiltDependencies`. Сверься с документацией своей версии pnpm.

## `Dockerfile` для Node.js-сервиса

```dockerfile
ARG NODE_VERSION=24
FROM node:${NODE_VERSION}-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

FROM node:${NODE_VERSION}-bookworm-slim AS runtime
ENV NODE_ENV=production
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force
COPY --from=build /app/dist ./dist
USER node
EXPOSE 3000
CMD ["node", "dist/server.js"]
```

Замени номер версии на актуальную LTS-ветку проекта (см. [Node.js](nodejs.md)). Для pnpm используй `pnpm install --frozen-lockfile --prod` и копируй `pnpm-lock.yaml`; для yarn — `yarn install --immutable` и `.yarnrc.yml` с `yarn.lock`.

## Пример CI

Готовые конфигурации GitHub Actions и GitLab CI с матрицей Node.js, кэшированием, E2E и аудитом смотри в [руководстве по CI](ci.md).
