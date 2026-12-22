# Паттерны обработки ошибок

## Коды ответов, которые имеют значение

Провайдеры webhook используют твой HTTP-код ответа, чтобы решить, что делать дальше:

| Код | Значение | Действие провайдера |
|------|---------|-----------------|
| `200-299` | Успех | Отметить как доставленное, без повтора |
| `400` | Некорректный запрос | Обычно без повтора (постоянная ошибка) |
| `401/403` | Ошибка аутентификации | Обычно без повтора |
| `404` | Не найдено | Обычно без повтора |
| `408` | Таймаут | Повтор |
| `429` | Превышен лимит запросов | Повтор после задержки |
| `500-599` | Ошибка сервера | Повтор с backoff |

### Ключевой принцип

**Возвращай 200 быстро, обрабатывай асинхронно.**

Если обработка занимает больше нескольких секунд, провайдер может получить таймаут и повторить запрос, что приведёт к повторной обработке.

```javascript
app.post('/webhooks', async (req, res) => {
  // Проверяем подпись
  if (!verifySignature(req)) {
    return res.status(401).send('Invalid signature');
  }
  
  // Быстрая валидация
  const event = parseEvent(req);
  if (!event) {
    return res.status(400).send('Invalid payload');
  }
  
  // Сразу возвращаем 200
  res.status(200).send('OK');
  
  // Обрабатываем асинхронно
  processEventAsync(event).catch(err => {
    console.error('Background processing failed:', err);
  });
});
```

## Плавная деградация

Проектируй обработчики так, чтобы они корректно деградировали при недоступности зависимостей.

### Паттерн 1: circuit breaker

```javascript
const CircuitBreaker = require('opossum');

const dbBreaker = new CircuitBreaker(async (query) => {
  return await db.query(query);
}, {
  timeout: 3000,
  errorThresholdPercentage: 50,
  resetTimeout: 30000
});

app.post('/webhooks', async (req, res) => {
  try {
    await dbBreaker.fire('INSERT INTO events ...');
    res.status(200).send('OK');
  } catch (err) {
    if (err.message === 'Breaker is open') {
      // База данных недоступна — просим повторить
      return res.status(503).send('Service temporarily unavailable');
    }
    throw err;
  }
});
```

### Паттерн 2: резервная очередь

Когда основная обработка не удалась, ставь событие в очередь на потом:

```javascript
app.post('/webhooks', async (req, res) => {
  const event = parseEvent(req);
  
  try {
    await processEvent(event);
    res.status(200).send('OK');
  } catch (err) {
    console.error('Processing failed, queueing for retry:', err);
    
    // Ставим в очередь на обработку позже
    await queue.add('webhook-retry', {
      event,
      attempt: 1,
      error: err.message
    });
    
    // Всё равно возвращаем 200 — мы приняли ответственность
    res.status(200).send('Queued');
  }
});
```

## Логирование ошибок webhook

Хорошее логирование необходимо для отладки проблем с webhook.

### Что логировать

```javascript
app.post('/webhooks', async (req, res) => {
  const requestId = req.headers['x-request-id'] || uuid();
  const eventId = req.body?.id;
  const eventType = req.body?.type;
  
  console.log({
    level: 'info',
    message: 'Webhook received',
    requestId,
    eventId,
    eventType,
    provider: 'stripe'
  });
  
  try {
    await processEvent(req.body);
    
    console.log({
      level: 'info',
      message: 'Webhook processed successfully',
      requestId,
      eventId,
      eventType,
      duration: Date.now() - startTime
    });
    
    res.status(200).send('OK');
  } catch (err) {
    console.error({
      level: 'error',
      message: 'Webhook processing failed',
      requestId,
      eventId,
      eventType,
      error: err.message,
      stack: err.stack
    });
    
    res.status(500).send('Processing failed');
  }
});
```

### Структурированное логирование

Используй структурированное логирование, чтобы упростить поиск:

```javascript
const logger = require('pino')();

logger.info({
  webhook: {
    provider: 'stripe',
    eventId: event.id,
    eventType: event.type,
    deliveryAttempt: req.headers['stripe-webhook-attempt']
  }
}, 'Processing webhook');
```

## Очереди недоставленных сообщений

Для событий, которые раз за разом не удаётся обработать, используй очередь недоставленных сообщений (DLQ).

### Паттерн: DLQ с отслеживанием повторов

```javascript
const MAX_RETRIES = 5;

async function processWithRetry(event, attempt = 1) {
  try {
    await processEvent(event);
  } catch (err) {
    if (attempt >= MAX_RETRIES) {
      // Перемещаем в очередь недоставленных сообщений
      await dlq.add('failed-webhooks', {
        event,
        error: err.message,
        attempts: attempt,
        failedAt: new Date()
      });
      
      // Оповещаем команду
      await alerting.send({
        severity: 'high',
        message: `Webhook failed after ${attempt} attempts`,
        eventId: event.id,
        error: err.message
      });
      
      return;
    }
    
    // Повторяем с экспоненциальной задержкой
    const delay = Math.pow(2, attempt) * 1000;
    await queue.add('webhook-retry', { event, attempt: attempt + 1 }, {
      delay
    });
  }
}
```

### Разбор событий с ошибками

Создай инструменты для просмотра и повторной обработки событий из DLQ:

```javascript
// Список событий с ошибками
app.get('/admin/dlq', async (req, res) => {
  const failed = await dlq.getJobs(['failed']);
  res.json(failed.map(job => ({
    id: job.id,
    eventId: job.data.event.id,
    eventType: job.data.event.type,
    error: job.data.error,
    failedAt: job.data.failedAt
  })));
});

// Повторная обработка события с ошибкой
app.post('/admin/dlq/:jobId/replay', async (req, res) => {
  const job = await dlq.getJob(req.params.jobId);
  
  // Возвращаем в основную очередь
  await queue.add('webhook-process', job.data.event);
  await job.remove();
  
  res.json({ status: 'replayed' });
});
```

## Обработка таймаутов

Провайдеры обычно ждут ответ 5–30 секунд. Длительные операции обрабатывай осторожно.

### Паттерн: подтверди и обработай

```javascript
app.post('/webhooks', async (req, res) => {
  // Проверяем и сразу подтверждаем
  const event = validateEvent(req);
  if (!event) {
    return res.status(400).send('Invalid');
  }
  
  // Фиксируем получение события
  await db.query(
    'INSERT INTO webhook_events (id, payload, status) VALUES ($1, $2, $3)',
    [event.id, event, 'received']
  );
  
  // Подтверждаем получение
  res.status(200).send('OK');
  
  // Обрабатываем в фоне
  setImmediate(async () => {
    try {
      await processEvent(event);
      await db.query(
        'UPDATE webhook_events SET status = $1 WHERE id = $2',
        ['processed', event.id]
      );
    } catch (err) {
      await db.query(
        'UPDATE webhook_events SET status = $1, error = $2 WHERE id = $3',
        ['failed', err.message, event.id]
      );
    }
  });
});
```

## Проверки состояния

Предоставь эндпоинты проверки состояния для мониторинга:

```javascript
app.get('/health', async (req, res) => {
  const checks = {
    database: await checkDatabase(),
    queue: await checkQueue(),
    timestamp: new Date()
  };
  
  const healthy = Object.values(checks).every(c => c === true || c instanceof Date);
  
  res.status(healthy ? 200 : 503).json(checks);
});
```
