# Сервер MCP на Node.js и TypeScript

Для регистрации инструментов используй `McpServer` из [официального TypeScript SDK](https://raw.githubusercontent.com/modelcontextprotocol/typescript-sdk/main/README.md).
Примеры рассчитаны на ветку SDK 1.x с поддержкой `registerTool` и объектных схем Zod. Перед переносом сверь сигнатуры с установленной версией.
[Общие правила](./mcp_best_practices.md) описывают выбор транспорта, разрешения и формат результатов.

## Структура проекта

Имя сервера записывай строчными буквами по шаблону `{service}-mcp-server`: `github-mcp-server`, `jira-mcp-server`, `stripe-mcp-server`.
Не включай в имя версию, дату или отдельную операцию.

```text
example-mcp-server/
├── package.json
├── tsconfig.json
├── README.md
├── src/
│   ├── index.ts       # Создание сервера, регистрация и запуск
│   ├── types.ts       # Общие типы и интерфейсы
│   ├── tools/         # Инструменты по предметным областям
│   ├── services/      # Клиенты внешних сервисов и общие функции
│   ├── schemas/       # Схемы Zod
│   └── constants.ts   # Адрес сервиса и ограничения
└── dist/              # Результат сборки с точкой входа index.js
```

Для небольшого примера достаточно `src/index.ts`. По мере роста выноси общие части, не копируй клиент, обработку исключений, выбор полей и пагинацию в каждый инструмент.

### package.json

```json
{
    "name": "example-mcp-server",
    "version": "1.0.0",
    "description": "Сервер MCP для сервиса Example",
    "type": "module",
    "main": "dist/index.js",
    "scripts": {
        "start": "node dist/index.js",
        "dev": "tsx watch src/index.ts",
        "build": "tsc",
        "clean": "rm -rf dist"
    },
    "engines": {"node": ">=22"},
    "dependencies": {
        "@modelcontextprotocol/sdk": "^1.25.0",
        "axios": "^1.7.9",
        "zod": "^3.25.76"
    },
    "devDependencies": {
        "@types/node": "^22.10.0",
        "tsx": "^4.19.2",
        "typescript": "^5.7.2"
    }
}
```

### tsconfig.json

```json
{
    "compilerOptions": {
        "target": "ES2022",
        "module": "Node16",
        "moduleResolution": "Node16",
        "lib": ["ES2022"],
        "outDir": "./dist",
        "rootDir": "./src",
        "strict": true,
        "esModuleInterop": true,
        "skipLibCheck": true,
        "forceConsistentCasingInFileNames": true,
        "declaration": true,
        "declarationMap": true,
        "sourceMap": true,
        "allowSyntheticDefaultImports": true
    },
    "include": ["src/**/*"],
    "exclude": ["node_modules", "dist"]
}
```

## Схема и описание инструмента

Используй `snake_case` с префиксом сервиса: `slack_send_message`, `github_create_issue`, `asana_list_tasks`.
В `server.registerTool` передавай `title`, `description`, `inputSchema` и `annotations` явно. Комментарий JSDoc не становится описанием автоматически.
Передавай схему Zod, а не произвольный объект JSON Schema. В версиях SDK, принимающих только набор полей, проверь, сохраняются ли ограничения уровня объекта при передаче `.shape`.

```typescript
import { z } from "zod";

const CreateUserSchema = z.object({
    name: z.string().trim().min(1, "Укажи имя").max(100).describe("Полное имя"),
    email: z.string().email("Некорректный адрес").describe("Рабочая почта"),
    age: z.number().int("Возраст должен быть целым числом").min(0).max(150)
        .describe("Возраст в полных годах")
}).strict();

type CreateUserInput = z.infer<typeof CreateUserSchema>;
```

`z.infer` даёт тип после разбора и применения значений по умолчанию. Если нужно описать исходные аргументы до проверки, используй `z.input<typeof CreateUserSchema>`.
Полученные из сети данные считай `unknown`, пока их не проверит схема. Параметр типа в `axios.get<T>` сам по себе данные не проверяет.

## Полный пример поиска пользователей

В примере сервис условный. Перед подключением замени `API_BASE_URL`, проверь способ авторизации и формат `GET users/search` или настрой тестовый ответ.
Сервис принимает `q`, `limit`, `offset` и возвращает `total` и `users` в устойчивом порядке.
В одном файле собраны входная схема, проверка ответа, общий клиент, обработка ошибок, два формата вывода и подключение `stdio`.

```typescript
#!/usr/bin/env node
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js";
import axios from "axios";
import { z } from "zod";

const API_BASE_URL = "https://api.example.com/v1";
const CHARACTER_LIMIT = 25000;

enum ResponseFormat {
    MARKDOWN = "markdown",
    JSON = "json"
}

const PaginationSchema = z.object({
    limit: z.number().int().min(1).max(100).default(20).describe("Размер страницы"),
    offset: z.number().int().nonnegative().default(0).describe("Сколько записей пропустить")
}).strict();

const UserSearchInputSchema = PaginationSchema.extend({
    query: z.string().trim().min(2).max(200).describe("Имя, почта или команда: john, team:marketing"),
    response_format: z.nativeEnum(ResponseFormat).default(ResponseFormat.MARKDOWN)
        .describe("markdown для чтения или json для обработки")
}).strict();

type UserSearchInput = z.infer<typeof UserSearchInputSchema>;

const UserSchema = z.object({
    id: z.string(), name: z.string(), email: z.string().email(),
    team: z.string().optional(), active: z.boolean()
});
const SearchResultSchema = z.object({
    total: z.number().int().nonnegative(), users: z.array(UserSchema)
});
type SearchResult = z.infer<typeof SearchResultSchema>;

const client = axios.create({
    baseURL: API_BASE_URL, timeout: 30000, maxRedirects: 0,
    headers: { Accept: "application/json" }
});

async function makeApiRequest<T>(endpoint: string, params: Record<string, string | number>,
                                 schema: z.ZodType<T>): Promise<T> {
    const response = await client.get<unknown>(endpoint, { params });
    return schema.parse(response.data);
}

function handleApiError(error: unknown): string {
    if (axios.isAxiosError(error)) {
        if (error.code === "ECONNABORTED") return "Истекло время ожидания. Повтори поиск позже.";
        switch (error.response?.status) {
            case 401: return "Проверь учётные данные сервиса.";
            case 403: return "Проверь разрешение на просмотр пользователей.";
            case 404: return "Ресурс не найден. Проверь адрес и идентификатор.";
            case 429: return "Квота исчерпана. Подожди перед следующим запросом.";
            default: return "Сервис недоступен. Проверь соединение.";
        }
    }
    if (error instanceof z.ZodError) return "Формат данных сервиса не совпал со схемой.";
    return "Не удалось выполнить поиск. Проверь журнал сервера.";
}

function reply(text: string, isError = false): CallToolResult {
    return { content: [{ type: "text", text }], isError };
}

function formatResults(data: SearchResult, params: UserSearchInput): CallToolResult {
    const { total } = data;
    const { offset, limit, response_format } = params;
    let count = Math.min(limit, data.users.length);
    while (true) {
        const users = data.users.slice(0, count);
        const next = offset + count;
        const has_more = next < total;
        if (!count && has_more) return reply("Пустая промежуточная страница. Повтори поиск с offset=0.", true);
        const truncated = count < data.users.length;
        const notice = truncated ? "Выдача сокращена. Уточни фильтр или запроси продолжение." : undefined;
        const page = { total, count, offset, users, has_more,
            next_offset: has_more ? next : undefined, truncated, truncation_message: notice };
        const lines = ["# Результаты поиска", `Найдено: ${total}. На странице: ${count}.`];
        for (const user of users) {
            lines.push(`## ${user.name} (${user.id})`, `- Почта: ${user.email}`);
            if (user.team) lines.push(`- Команда: ${user.team}`);
        }
        if (!count) lines.push("На этой странице нет пользователей.");
        if (notice) lines.push(notice);
        if (has_more) lines.push(`Продолжение: offset=${next}`);
        const text = response_format === ResponseFormat.JSON ? JSON.stringify(page) : lines.join("\n");
        if (text.length <= CHARACTER_LIMIT) return reply(text);
        if (count <= 1) return reply("Одна запись превышает лимит. Запроси краткую карточку.", true);
        count = Math.floor(count / 2);
    }
}

const server = new McpServer({ name: "example-mcp-server", version: "1.0.0" });
server.registerTool("example_search_users", {
    title: "Поиск пользователей Example",
    description: `Ищет существующие профили по части имени, почте или команде. Не создаёт записи.
Параметры: query (строка 2–200 символов), limit (целое 1–100, обычно 20),
offset (целое от 0, обычно 0), response_format (markdown по умолчанию или json).
Например, john ищет по имени, team:marketing — по команде. Для создания нужен другой инструмент.
JSON: total, count, offset (числа), users (массив объектов со строками id, name, email,
необязательной team и логическим active), has_more и truncated (логические),
next_offset (число при наличии продолжения), truncation_message (строка при сокращении).
Пустой массив означает отсутствие записей на странице. При 429 подожди.`,
    inputSchema: UserSearchInputSchema,
    annotations: { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: true }
}, async (params: UserSearchInput): Promise<CallToolResult> => {
    try {
        const data = await makeApiRequest("users/search", {
            q: params.query, limit: params.limit, offset: params.offset
        }, SearchResultSchema);
        return formatResults(data, params);
    } catch (error: unknown) {
        return reply(handleApiError(error), true);
    }
});

async function main(): Promise<void> {
    const key = process.env.EXAMPLE_API_KEY;
    if (!key) throw new Error("Не задана EXAMPLE_API_KEY");
    client.defaults.headers.common.Authorization = `Bearer ${key}`;
    await server.connect(new StdioServerTransport());
    console.error("Сервер Example подключён через stdio");
}

main().catch(() => {
    console.error("Не удалось запустить сервер. Проверь EXAMPLE_API_KEY и транспорт.");
    process.exitCode = 1;
});
```

### Проверка контракта

Для `tools/call` передавай поля непосредственно в `arguments`, без дополнительного объекта `params`:

```json
{"name":"example_search_users","arguments":{"query":"john","limit":1,"response_format":"json"}}
```

Пример текста после разбора JSON из `content[0].text`:

```json
{
    "total": 2, "count": 1, "offset": 0,
    "users": [{"id":"U123","name":"John Doe","email":"john@example.com","active":true}],
    "has_more": true, "next_offset": 1, "truncated": false
}
```

Для второй страницы повтори запрос с `offset=1`. Для Markdown опусти `response_format`.
Проверь, что `limit=0`, `query=" "` и неизвестное поле не доходят до сервиса. Подставь ответ без `active`: обработчик должен вернуть ошибку схемы, а не считать пользователя активным.
Проверяй ошибки через `axios.isAxiosError` и `instanceof z.ZodError`, используй `?.` для необязательных полей и `??`, если ноль и `false` значимы.

## Ресурсы и уведомления

Для документа по имени достаточно URI. Если требуются сложные условия поиска, проверка нескольких связанных объектов или запись, регистрируй инструмент.
Вставь регистрацию до `server.connect`. Здесь таблица одновременно ограничивает доступ к разрешённым документам и позволяет перечислить их без чтения произвольных путей.

```typescript
import { ResourceTemplate } from "@modelcontextprotocol/sdk/server/mcp.js";

const documents = new Map([["intro", "Введение"], ["help", "Справка"]]);
const template = new ResourceTemplate("file://documents/{name}", {
    list: async () => ({
        resources: Array.from(documents.keys(), name => ({
            name, uri: `file://documents/${name}`, mimeType: "text/plain"
        }))
    })
});
server.registerResource("documents", template,
    { description: "Доступ к документу по имени", mimeType: "text/plain" },
    async (uri, { name }) => {
        const text = typeof name === "string" ? documents.get(name) : undefined;
        if (text === undefined) throw new Error("Документ не найден");
        return { contents: [{ uri: uri.href, mimeType: "text/plain", text }] };
    });
```

При динамическом изменении списка инструментов или ресурсов уведомляй клиента только после фактического изменения. Проверь, не делает ли это уже SDK.

```typescript
server.sendToolListChanged();       // notifications/tools/list_changed
server.sendResourceListChanged();   // notifications/resources/list_changed
```

## Транспорт и сборка

Для локального процесса используй `StdioServerTransport`. Не пиши сообщения в `stdout`.
Для веб-службы настрой `StreamableHTTPServerTransport` из `@modelcontextprotocol/sdk/server/streamableHttp.js` и передавай запросы через `handleRequest` после проверки доступа. Не смешивай состояние разных сессий.
Для прежнего клиента SSE в обработчике потока возможен отдельный экземпляр сервера:

```typescript
import { SSEServerTransport } from "@modelcontextprotocol/sdk/server/sse.js";

const sseTransport = new SSEServerTransport("/message", response);
await server.connect(sseTransport);
```

Здесь `response` — открытый HTTP-ответ. Входящие сообщения направляй на `/message` в транспорт нужной сессии, при отключении освобождай её ресурсы. Не подключай этот транспорт поверх уже открытого `stdio`.

```bash
npm install
npm run build
# Альтернативные способы запуска в отдельном терминале
npm start
npm run dev
```

## Контрольный список

- [ ] Инструменты решают основные задачи, различаются по названиям и не скрывают побочные эффекты.
- [ ] Каждый `registerTool` содержит название, описание, схему входа, корректные аннотации, примеры и описание результата.
- [ ] Включён `strict`, определены типы структур, нет `any`, асинхронные обработчики типизированы через `Promise<T>`.
- [ ] Проверяются входные данные и ответы сервиса. Общие операции вынесены в функции, сетевые вызовы ограничены по времени.
- [ ] Есть фильтры, пагинация и предупреждение о сокращении; следующая страница не пропускает записи.
- [ ] Выбраны нужные транспорт, ресурсы и уведомления. Журналы не мешают обмену сообщениями.
- [ ] `npm run build` проходит, `dist/index.js` существует, импорты разрешаются, клиент видит инструменты и получает ожидаемые ответы и ошибки.
- [ ] Выполнена [оценка на независимых задачах](./evaluation.md). Для `stdio` проверочный скрипт запускает `node dist/index.js` сам.
