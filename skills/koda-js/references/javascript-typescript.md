# Современный JavaScript и TypeScript

Руководство задаёт практические правила написания, рефакторинга и проверки кода на JavaScript и TypeScript. Идиомы ниже относятся к современному стандарту ECMAScript и актуальным версиям TypeScript; конкретные возможности сверяй с версией проекта и [примечаниями к выпускам TypeScript](https://devblogs.microsoft.com/typescript/) и [MDN](https://developer.mozilla.org/ru/docs/Web/JavaScript).

## Шаг 1. Определи версию и формат модулей

```sh
node -v
npx tsc -v
```

Проверь:
- `package.json` → `"type": "module"` или `"commonjs"`, поля `engines`, `packageManager`;
- `tsconfig.json` → `target`, `lib`, `module`, `moduleResolution`, `strict`;
- `.nvmrc` / `.node-version` и матрицу CI — язык и API не должны быть новее минимально поддерживаемой версии.

**Правило:** если проект собирается сборщиком, смотри [сборку](build.md); если запускается напрямую в Node.js, смотри [Node.js](nodejs.md).

## Шаг 2. ESM и CommonJS

- Для нового кода выбирай **ESM**: `import`/`export`, `"type": "module"` в `package.json`, расширения `.mjs` и `.cjs` для точечных исключений.
- В ESM нет `__dirname` и `require`. Используй `import.meta.dirname`, `import.meta.filename` или `fileURLToPath(new URL('./file', import.meta.url))`:

```ts
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

const configPath = fileURLToPath(new URL("../config.json", import.meta.url));
const raw = await readFile(configPath, "utf8");
```

- Не смешивай ESM и CommonJS в одном пакете без причины. Для CommonJS используй `require` и `module.exports`, для ESM — `export default` и именованные экспорты (именованные экспорты удобнее для tree-shaking и рефакторинга).
- Относительные импорты в ESM указывай с расширением файла (`.js` для скомпилированного кода, `.ts` при `allowImportingTsExtensions` или `rewriteRelativeImportExtensions`).
- Динамический импорт `await import("./module.js")` — штатный способ ленивой загрузки и условной загрузки кода.

## Шаг 3. Настрой `tsconfig.json`

Минимальная база для нового проекта:

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "lib": ["ES2023"],
    "module": "nodenext",
    "moduleResolution": "nodenext",
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "noImplicitOverride": true,
    "noFallthroughCasesInSwitch": true,
    "verbatimModuleSyntax": true,
    "isolatedModules": true,
    "skipLibCheck": true,
    "noEmit": true
  },
  "include": ["src"]
}
```

Как выбирать ключевые опции:

| Опция | Когда и зачем |
|---|---|
| `strict` | Обязательна. В новых мажорных версиях TypeScript включена по умолчанию, но явная запись не зависит от версии |
| `module` и `moduleResolution` | `nodenext` для кода под Node.js; `preserve` и `bundler` для Vite, webpack и других сборщиков |
| `verbatimModuleSyntax` | Требует `import type` для типов и не даёт компилятору молча удалять импорты — предсказуемо для сборщиков |
| `isolatedModules` | Обязательна, когда каждый файл транспилируется отдельно (esbuild, swc, Vite) |
| `erasableSyntaxOnly` | Включай, если код должен запускаться напрямую в Node.js через type stripping: запрещает `enum`, `namespace` с кодом, parameter properties, `import =` |
| `noUncheckedIndexedAccess` | Добавляет `undefined` при обращении по индексу — заставляет проверять границы массивов и словарей |
| `exactOptionalPropertyTypes` | Различает «свойства нет» и «свойство равно `undefined`». Включай осознанно: на старом коде даёт много ошибок |
| `rewriteRelativeImportExtensions` | Переписывает `.ts` в относительных импортах на `.js` при компиляции через `tsc` |
| `allowImportingTsExtensions` | Разрешает импортировать `.ts`; требует `noEmit` или `emitDeclarationOnly` |
| `skipLibCheck` | Ускоряет проверку и скрывает ошибки в чужих `.d.ts`; типы своего кода всё равно проверяются |

- Для сборщика обычно достаточно `noEmit: true`: типы проверяет `tsc --noEmit`, а бандл собирает Vite или esbuild.
- Для библиотеки и сервера без сборщика компилируй `tsc -p tsconfig.build.json` с `declaration`, `declarationMap`, `sourceMap`, `outDir` и `rootDir`.
- В монорепозитории используй `references` и `tsc -b`, чтобы проверять пакеты по отдельности и кэшировать результат.
- Не понижай `strict` ради обхода ошибки. Исправляй тип или ставь точечную проверку, а не глобальный флаг.

## Шаг 4. Типы вместо `any`

- `any` отключает проверку и распространяется по коду. Вместо него — `unknown`, дженерики, объединения и уточнение типов.
- Внешние данные (ответ HTTP, тело запроса, `JSON.parse`, `process.env`, файл, сообщение из очереди) имеют тип `unknown`. Сначала валидируй, потом используй.
- Сужай `unknown` через `typeof`, `instanceof`, `in`, проверку на `null`, а также через пользовательские type guard и assertion functions:

```ts
function isRecord(value: unknown): value is Record<string, unknown> {
    return typeof value === "object" && value !== null && !Array.isArray(value);
}

function parseUser(payload: unknown): User {
    if (!isRecord(payload) || typeof payload.id !== "string") {
        throw new Error("Некорректный ответ сервера: ожидается поле id");
    }
    return { id: payload.id };
}
```

- Для схем внешних данных используй библиотеку валидации (`zod`, `valibot`, `ajv`, `io-ts`) и выводи типы из схемы (`z.infer<typeof UserSchema>`), чтобы схема и тип не расходились:

```ts
import { z } from "zod";

const UserSchema = z.object({
    id: z.string().uuid(),
    email: z.string().email(),
    roles: z.array(z.enum(["admin", "user"])).default([]),
});

type User = z.infer<typeof UserSchema>;

const user = UserSchema.parse(await response.json());
```

- Для литералов и конфигураций используй `as const` и `satisfies`, чтобы сохранить точные типы и проверить соответствие:

```ts
const ROUTES = {
    home: "/",
    users: "/users",
} as const satisfies Record<string, `/${string}`>;
```

- Для вариантов состояния используй размеченные объединения и проверку исчерпаемости:

```ts
type State =
    | { status: "idle" }
    | { status: "loading" }
    | { status: "error"; error: Error }
    | { status: "ready"; data: string[] };

function assertNever(value: never): never {
    throw new Error(`Необработанный вариант: ${JSON.stringify(value)}`);
}
```

- Не подавляй ошибки `@ts-ignore`. Если подавление неизбежно, используй `@ts-expect-error` с комментарием и причиной: он сломает сборку, когда ошибка исчезнет.
- Избегай `as` для приведения несовместимых типов; `as unknown as T` допустим только на границе с непроверенным кодом.

## Шаг 5. Async/await и обработка ошибок

- Используй `async`/`await` вместо цепочек `.then()`; несколько независимых операций запускай параллельно через `Promise.all` или `Promise.allSettled`.
- Не используй `async`-колбэк в `forEach`: он не дожидается результата. Для последовательной обработки — `for...of`, для параллельной — `Promise.all(items.map(...))`.
- Не оставляй «висящие» промисы: `await` или явно обрабатывай `.catch()`. В ESLint за это отвечают правила `no-floating-promises` и `no-misused-promises` из `typescript-eslint`.
- В `catch` переменная имеет тип `unknown`. Сужай её и сохраняй исходную причину:

```ts
class PaymentError extends Error {
    constructor(message: string, options?: { cause?: unknown }) {
        super(message, options);
        this.name = "PaymentError";
    }
}

try {
    await chargeCard(order);
} catch (error) {
    if (error instanceof CardDeclinedError) {
        throw new PaymentError("Карта отклонена", { cause: error });
    }
    throw error;
}
```

- Не бросай строки и объекты, только `Error` и его наследники. Не глотай ошибки пустым `catch {}` без комментария и логирования.
- Для `Promise.any` используй `AggregateError`, для частичных сбоев — `Promise.allSettled` и явную проверку `status`.
- Не используй `process.exit()` внутри библиотечного кода: выставляй `process.exitCode` или пробрасывай ошибку.

## Шаг 6. Отмена и таймауты

- Передавай `AbortSignal` во все долгие операции: `fetch`, запросы к БД, чтение файлов, ожидание таймеров:

```ts
async function loadProfile(userId: string, signal: AbortSignal): Promise<Profile> {
    const response = await fetch(`/api/users/${userId}`, { signal });
    if (!response.ok) {
        throw new Error(`HTTP ${response.status}`);
    }
    return ProfileSchema.parse(await response.json());
}

const signal = AbortSignal.timeout(5_000);
const profile = await loadProfile("42", signal);
```

- Объединяй сигналы через `AbortSignal.any([controller.signal, AbortSignal.timeout(5_000)])`.
- Обрабатывай `AbortError` отдельно от настоящих сбоев и не логируй отмену как ошибку.
- Проверяй `signal.aborted` перед записью результата, чтобы отменённая операция не изменила состояние.

## Шаг 7. Копирование и неизменяемость

- Не мутируй входные параметры функций и общие объекты. Возвращай новые значения.
- Для поверхностной копии используй `{ ...obj }`, `[...arr]`; для глубокой — `structuredClone(value)`. Он не клонирует функции, DOM-узлы и символы и превращает экземпляры классов в обычные объекты.
- В типах отмечай неизменяемость через `readonly` и `ReadonlyArray<T>`:

```ts
function sortByName(users: readonly User[]): readonly User[] {
    return [...users].sort((a, b) => a.name.localeCompare(b.name, "ru"));
}
```

- Для словарей с внешними ключами используй `Map` или `Object.create(null)`, чтобы ключи `__proto__`, `constructor` и `prototype` не ломали объект.
- `Object.freeze()` защищает только поверхностно; не считай его глубокой защитой.
- Обновляй вложенное состояние через копирование по пути, а не точечной мутацией:

```ts
const next = {
    ...state,
    filters: { ...state.filters, status: "active" },
};
```

## Полезные встроенные возможности

- `structuredClone`, `Object.hasOwn`, `Array.prototype.at`, `toSorted`/`toReversed`/`toSpliced`/`with`, `Object.groupBy`, `Promise.withResolvers`, `AbortSignal.any`.
- Глобальные `fetch`, `URL`, `URLSearchParams`, `FormData`, `Headers`, `crypto.randomUUID()`, `crypto.subtle`.
- Проверяй поддержку в минимальной версии Node.js и в целевых браузерах проекта (см. `browserslist` и `build.target`); для старых сред сверяйся с [MDN](https://developer.mozilla.org/ru/docs/Web/JavaScript) и [Node.js](https://nodejs.org/api/).

## Чек-лист

- [ ] `strict` включён, `tsc --noEmit` проходит без ошибок.
- [ ] Новый код на ESM, относительные импорты с расширениями, `import type` для типов.
- [ ] Внешние данные валидируются, а не приводятся через `as` или `any`.
- [ ] Все промисы ожидаются или обрабатываются, ошибки — экземпляры `Error` с `cause`.
- [ ] Долгие операции принимают `AbortSignal`, отмена обработана отдельно.
- [ ] Входные объекты не мутируются, словари с внешними ключами защищены от prototype pollution.
