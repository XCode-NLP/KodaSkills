# Node.js

Руководство по современному Node.js: версии и LTS, импорты, конфигурация, потоки, многопоточность, плавное завершение и диагностика. Флаги и API сверяй с [документацией CLI](https://nodejs.org/api/cli.html) и [документацией API](https://nodejs.org/api/), не додумывай их.

## Шаг 1. Определи версию и срок поддержки

```sh
node -v
npm -v
```

Проверь `.nvmrc` или `.node-version`, поле `engines.node` в `package.json`, образы в `Dockerfile` и матрицу CI. Актуальные ветки и даты поддержки смотри на [странице релизов Node.js](https://nodejs.org/en/about/previous-releases):

- **Current** — свежая ветка, не для продакшена.
- **Active LTS** — рекомендуемый выбор для нового проекта и продакшена.
- **Maintenance LTS** — только исправления ошибок и уязвимостей; планируй обновление.
- **End-of-Life** — исправления не выпускаются; настаивай на обновлении.

Исправления безопасности выходят в [блоге безопасности Node.js](https://nodejs.org/en/blog/vulnerability). Не фиксируй в коде конкретный номер версии из навыка: определяй его по проекту и сверяй с первоисточником.

В `package.json` фиксируй минимальную версию:

```json
{
  "engines": {
    "node": ">=24"
  }
}
```

В `.npmrc` добавь `engine-strict=true`, чтобы установка падала на неподходящей версии Node.js.

## Шаг 2. Импорты и модули

- Используй префикс `node:` для встроенных модулей: `node:fs/promises`, `node:path`, `node:url`, `node:crypto`, `node:stream/promises`, `node:worker_threads`, `node:test`, `node:assert/strict`. Он отличает встроенный модуль от пакета с тем же именем.
- Предпочитай `node:fs/promises` и `fs/promises` синхронным вызовам в коде сервера. Синхронные операции блокируют event loop.
- Для путей используй `node:path` (`path.join`, `path.resolve`), для URL — глобальный `URL` и `pathToFileURL` / `fileURLToPath`.
- Современный Node.js умеет запускать `.ts`-файлы с erasable-синтаксисом без сборки (type stripping включён по умолчанию в актуальных LTS). Если рассчитываешь на это, включи `erasableSyntaxOnly` в `tsconfig.json` и не используй `enum`, `namespace` с кодом и parameter properties.

## Шаг 3. Конфигурация и `process.env`

- Читай переменные окружения один раз на старте, валидируй схемой и передавай дальше типизированный объект конфигурации. Не разбрасывай `process.env.X` по коду.

```ts
import { z } from "zod";

const EnvSchema = z.object({
    PORT: z.coerce.number().int().min(1).max(65_535).default(3000),
    DATABASE_URL: z.string().url(),
    NODE_ENV: z.enum(["development", "test", "production"]).default("development"),
});

export const env = EnvSchema.parse(process.env);
```

- `z.coerce.number()` нужен потому, что все переменные окружения — строки.
- Для локальной загрузки `.env` используй встроенные средства Node.js: флаг `node --env-file=.env` или `node --env-file-if-exists=.env`, либо `process.loadEnvFile()`. Библиотека `dotenv` нужна только для особых случаев.
- Файлы `.env*` (кроме `.env.example`) не коммить. Значения из настоящего окружения имеют приоритет над файлом.
- Не логируй конфигурацию целиком: в ней могут быть токены и строки подключения.
- Не полагайся на `NODE_ENV` как на механизм безопасности; используй его только для выбора режима сборки и поведения.

## Шаг 4. Запуск и диагностика

```sh
node --watch src/server.ts        # перезапуск при изменении файлов
node --run test                   # запуск скрипта из package.json без npm
node --inspect src/server.ts      # отладчик на 127.0.0.1:9229
node --inspect-brk src/server.ts  # остановиться на первой строке
node --cpu-prof src/server.ts     # профиль CPU в *.cpuprofile
node --heap-prof src/server.ts    # профиль кучи
node --prof src/server.ts         # профиль V8
node --prof-process isolate-*.log # разбор профиля V8
node --enable-source-maps dist/server.js
node --trace-warnings src/server.ts
```

- `--inspect` слушает только `127.0.0.1` по умолчанию. Не открывай отладчик в сеть на продакшене.
- Файл `.cpuprofile` открой в Chrome DevTools (вкладка Performance) или в `chrome://inspect`.
- `--prof` пишет `isolate-*.log`; обрабатывай его через `node --prof-process`.
- `--enable-source-maps` включает карты исходников в стектрейсах. В CI и продакшене включай её через `NODE_OPTIONS=--enable-source-maps`.
- Для замера задержек event loop используй `perf_hooks.monitorEventLoopDelay()` и `performance.now()`.

## Шаг 5. Потоки и файлы

- Для больших файлов и сетевых ответов используй потоки, а не `readFile` целиком.
- Соединяй потоки через `pipeline` из `node:stream/promises`: он корректно закрывает все потоки и пробрасывает ошибки.

```ts
import { createReadStream, createWriteStream } from "node:fs";
import { pipeline } from "node:stream/promises";
import { createGzip } from "node:zlib";

await pipeline(
    createReadStream("access.log"),
    createGzip(),
    createWriteStream("access.log.gz"),
);
```

- Для построчной обработки используй `readline.createInterface({ input, crlfDelay: Infinity })` или `Readable.from(asyncIterable)`.
- Учитывай обратное давление: не буферизуй неограниченно, не вызывай `write()` в цикле без проверки `write()` и события `drain`.
- Пути, приходящие извне, проверяй: разрешай только ожидаемый каталог (`path.resolve` + проверка префикса) и не допускай `..`.

## Шаг 6. `worker_threads` и загрузка CPU

- `worker_threads` нужен для тяжёлых вычислений (сжатие, парсинг, шифрование, обработка изображений), чтобы не блокировать event loop.
- Для ввода-вывода потоки и асинхронные API достаточны: создавать воркер на каждый запрос дорого.

```ts
import { isMainThread, parentPort, workerData, Worker } from "node:worker_threads";

if (isMainThread) {
    const worker = new Worker(new URL("./worker.js", import.meta.url), {
        workerData: { buffer: data },
    });
    const result = await new Promise((resolve, reject) => {
        worker.once("message", resolve);
        worker.once("error", reject);
        worker.once("exit", (code) => {
            if (code !== 0) reject(new Error(`Воркер завершился с кодом ${code}`));
        });
    });
} else {
    parentPort?.postMessage(processChunk(workerData.buffer));
}
```

- Передавай данные через `workerData` и `postMessage`. `ArrayBuffer` и `MessagePort` можно передавать с переносом владения (`transferList`), чтобы не копировать.
- Не используй воркеры для обмена общими изменяемыми объектами: изоляция памяти — их преимущество, а не проблема.
- Для пула воркеров применяй готовую библиотеку или собственный ограниченный пул; не создавай поток на задачу.

## Шаг 7. HTTP-сервер и плавное завершение

- Задавай таймауты сервера: `server.requestTimeout`, `server.headersTimeout`, `server.keepAliveTimeout`, а также таймауты на исходящие запросы (`AbortSignal.timeout`).
- Обрабатывай `SIGTERM` и `SIGINT`: перестань принимать новые соединения, дождись текущих запросов, закрой пулы и соединения с БД, затем выйди.

```ts
const server = http.createServer(handler);

let shuttingDown = false;

async function shutdown(signal: string): Promise<void> {
    if (shuttingDown) return;
    shuttingDown = true;
    console.error(`Получен ${signal}, завершаю работу`);

    const forceExit = setTimeout(() => process.exit(1), 10_000);
    forceExit.unref();

    server.close(() => {
        void closeDatabase().finally(() => process.exit(0));
    });
    server.closeIdleConnections();
}

process.once("SIGTERM", () => void shutdown("SIGTERM"));
process.once("SIGINT", () => void shutdown("SIGINT"));
```

- Принудительный таймаут должен быть меньше `terminationGracePeriodSeconds` в Kubernetes или таймаута остановки контейнера.
- `uncaughtException` и `unhandledRejection` логируй и завершай процесс с ненулевым кодом: продолжать работу в неопределённом состоянии нельзя.
- Для нескольких ядер используй несколько процессов или реплик (контейнеры, процесс-менеджер), а не `cluster` по умолчанию.

## Шаг 8. Ограничения рантайма

- Модель разрешений Node.js (`node --permission --allow-fs-read=./dist --allow-fs-read=./node_modules`) ограничивает доступ к файловой системе, дочерним процессам и сети. Включай её для сервисов с фиксированным набором ресурсов и сверяй флаги в документации `--permission`.
- `node --disable-proto=throw` запрещает менять `Object.prototype` через `__proto__` — дополнительная защита от prototype pollution.
- `NODE_OPTIONS` влияет на запуск дочерних процессов; не передавай через него секреты.
- Для ограничения памяти используй `--max-old-space-size`, но сначала измерь профиль: увеличение лимита не лечит утечку.

## Чек-лист

- [ ] Версия Node.js соответствует `engines`, `.nvmrc`, CI и образу контейнера; ветка поддерживается.
- [ ] Встроенные модули импортируются с префиксом `node:`, синхронных вызовов в обработчиках запросов нет.
- [ ] Конфигурация валидируется на старте, секреты не логируются и не попадают в репозиторий.
- [ ] Большие данные обрабатываются потоками через `pipeline`, обратное давление учитывается.
- [ ] Тяжёлые вычисления вынесены в `worker_threads`.
- [ ] Есть обработка `SIGTERM`/`SIGINT` с таймаутом принудительного выхода.
- [ ] Для диагностики используются `--inspect`, `--cpu-prof`, `--prof`, а не отладочный вывод в продакшене.
