# Паттерны повторных попыток

## Расписания повторных попыток провайдеров

У разных провайдеров разное поведение повторов. Понимание этих различий помогает проектировать устойчивые обработчики.

### Stripe

- Повторяет попытки до **3 дней** с экспоненциальной задержкой.
- Интервалы: 1 час, 2 часа, 4 часа, 8 часов и т. д.
- Панель управления показывает попытки доставки и позволяет повторить вручную.
- [Документация Stripe о повторах](https://docs.stripe.com/webhooks#retries)

### Shopify

- Повторяет попытки до **8 раз в течение 4 часов** с увеличивающимися интервалами.
- Таймаут 5 секунд на весь запрос ([устранение неполадок](https://shopify.dev/docs/apps/build/webhooks/troubleshooting-webhooks)); таймаут подключения 1 секунда ([проверка доставок](https://shopify.dev/docs/apps/build/webhooks/verify-deliveries)).
- После многократных сбоев подписки, созданные через Admin API, **удаляются**; подписки из конфигурации приложения — нет ([подписка](https://shopify.dev/docs/apps/build/webhooks/subscribe)).

### GitHub

- Повторяет попытки до **3 раз** в коротком окне.
- Короткие интервалы между повторами.
- Неудачные webhook видны в журнале доставок.
- [Документация GitHub о повторах](https://docs.github.com/en/webhooks)

## Проектирование обработчиков с учётом повторов

### Правило 1: всегда отвечай быстро

Провайдеры ждут ответ 5–30 секунд. Если твой обработчик работает дольше:

```javascript
// ПЛОХО — синхронная обработка
app.post('/webhooks', async (req, res) => {
  await sendEmail(event);        // 2 с
  await updateDatabase(event);   // 1 с
  await callExternalAPI(event);  // 5 с (может вызвать таймаут)
  res.status(200).send('OK');
});

// ХОРОШО — подтверждаем и обрабатываем асинхронно
app.post('/webhooks', async (req, res) => {
  await queue.add('process-webhook', event);
  res.status(200).send('OK');  // Возвращаем ответ сразу
});
```

### Правило 2: будь идемпотентным

Повторы означают дублирующиеся доставки. Твой обработчик должен безопасно их обрабатывать:

```javascript
app.post('/webhooks', async (req, res) => {
  const event = parseEvent(req);
  
  // Проверяем, обработано ли уже событие
  const processed = await db.query(
    'SELECT 1 FROM processed_events WHERE id = $1',
    [event.id]
  );
  
  if (processed.rows.length > 0) {
    // Уже обработано, но возвращаем 200, чтобы остановить повторы
    return res.status(200).send('OK');
  }
  
  await processEvent(event);
  res.status(200).send('OK');
});
```

### Правило 3: используй подходящие коды состояния

| Ситуация | Код состояния | Эффект |
|-----------|-------------|--------|
| Успешно обработано | `200` | Без повтора |
| Невалидная подпись | `401` | Без повтора |
| Невалидный payload | `400` | Без повтора |
| Временный сбой | `503` | Провайдер повторяет |
| Ошибка обработки | `500` | Провайдер повторяет |
| Превышен лимит запросов | `429` | Провайдер повторяет с backoff |

```javascript
app.post('/webhooks', async (req, res) => {
  // Постоянная ошибка — не повторять
  if (!verifySignature(req)) {
    return res.status(401).send('Invalid signature');
  }
  
  try {
    await processEvent(event);
    res.status(200).send('OK');
  } catch (err) {
    if (err.code === 'VALIDATION_ERROR') {
      // Некорректные данные — не повторять
      return res.status(400).send('Invalid data');
    }
    
    if (err.code === 'DATABASE_UNAVAILABLE') {
      // Временная ошибка — повторить
      return res.status(503).send('Database unavailable');
    }
    
    // Неизвестная ошибка — повторить
    res.status(500).send('Processing failed');
  }
});
```

## Экспоненциальная задержка

Когда реализуешь собственную логику повторов (например, для фоновых задач, завершившихся ошибкой), используй экспоненциальную задержку:

### Базовая экспоненциальная задержка

```javascript
function getRetryDelay(attempt, baseDelay = 1000, maxDelay = 3600000) {
  // 2^attempt * baseDelay, с джиттером
  const exponentialDelay = Math.pow(2, attempt) * baseDelay;
  const jitter = Math.random() * 1000;
  
  return Math.min(exponentialDelay + jitter, maxDelay);
}

// попытка 1: ~2 с
// попытка 2: ~4 с
// попытка 3: ~8 с
// попытка 4: ~16 с
// ...
```

### С очередью задач (Bull/BullMQ)

```javascript
const Queue = require('bull');

const webhookQueue = new Queue('webhooks', {
  defaultJobOptions: {
    attempts: 5,
    backoff: {
      type: 'exponential',
      delay: 1000  // Базовая задержка
    }
  }
});

webhookQueue.process(async (job) => {
  const { event } = job.data;
  await processEvent(event);
});

// Добавляем задачу
await webhookQueue.add('process', { event });
```

## Паттерн circuit breaker

Предотвращай каскадные сбои, когда зависимости недоступны:

```javascript
const CircuitBreaker = require('opossum');

const options = {
  timeout: 3000,               // Ошибка, если операция длится > 3 с
  errorThresholdPercentage: 50, // Размыкаем цепь, если 50% вызовов завершаются ошибкой
  resetTimeout: 30000          // Пробуем снова через 30 с
};

const breaker = new CircuitBreaker(processEvent, options);

breaker.on('open', () => {
  console.warn('Circuit breaker opened - too many failures');
});

breaker.on('halfOpen', () => {
  console.log('Circuit breaker testing...');
});

breaker.on('close', () => {
  console.log('Circuit breaker closed - service recovered');
});

app.post('/webhooks', async (req, res) => {
  try {
    await breaker.fire(event);
    res.status(200).send('OK');
  } catch (err) {
    if (breaker.opened) {
      // Цепь разомкнута — просим повторить позже
      return res.status(503).send('Service temporarily unavailable');
    }
    res.status(500).send('Processing failed');
  }
});
```

## Обработка таймаутов провайдера

Если провайдер получает таймаут до получения твоего ответа, он повторит запрос, даже если ты успешно обработал событие. Обрабатывай это с помощью идемпотентности:

```javascript
app.post('/webhooks', async (req, res) => {
  const event = parseEvent(req);
  
  // Начинаем обработку
  const startTime = Date.now();
  
  try {
    // Устанавливаем предупреждение о таймауте
    const timeoutWarning = setTimeout(() => {
      console.warn(`Processing ${event.id} taking too long (${Date.now() - startTime}ms)`);
    }, 10000);
    
    await processEvent(event);
    
    clearTimeout(timeoutWarning);
    
    // Проверяем, не приближаемся ли мы к таймауту
    if (Date.now() - startTime > 25000) {
      console.warn(`Processing ${event.id} completed but may timeout`);
    }
    
    res.status(200).send('OK');
  } catch (err) {
    // Логируем время обработки для отладки
    console.error(`Processing ${event.id} failed after ${Date.now() - startTime}ms:`, err);
    res.status(500).send('Failed');
  }
});
```

## Мониторинг паттернов повторов

Отслеживай метрики повторов, чтобы находить проблемы:

```javascript
const metrics = require('./metrics');

app.post('/webhooks', async (req, res) => {
  const deliveryAttempt = parseInt(req.headers['stripe-webhook-attempt'] || '1');
  
  metrics.increment('webhook.received', {
    provider: 'stripe',
    eventType: event.type,
    attempt: deliveryAttempt
  });
  
  if (deliveryAttempt > 1) {
    console.log(`Retry attempt ${deliveryAttempt} for event ${event.id}`);
    metrics.increment('webhook.retry', {
      provider: 'stripe',
      eventType: event.type,
      attempt: deliveryAttempt
    });
  }
  
  // Обработка...
});
```
