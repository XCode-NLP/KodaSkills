# Паттерны идемпотентности

## Зачем нужна идемпотентность

Провайдеры webhook гарантируют доставку **хотя бы один раз** (at least once), а не ровно один раз. Это значит:

- Одно и то же событие может быть доставлено несколько раз.
- Сетевые проблемы могут вызвать повторы даже после успешной обработки.
- Твой обработчик должен безопасно обрабатывать дубликаты событий.

Без идемпотентности ты можешь:
- Дважды списать деньги с клиента.
- Отправить дублирующиеся письма.
- Создать дублирующиеся записи.
- Повредить данные повторными операциями.

## Использование ID событий для дедупликации

Каждый провайдер webhook включает уникальный ID события. Используй его для обнаружения дубликатов.

### Stripe
```javascript
const eventId = event.id; // evt_1234567890
```

### Shopify
```javascript
const eventId = req.headers['x-shopify-webhook-id'];
```

### GitHub
```javascript
const eventId = req.headers['x-github-delivery']; // GUID
```

## Дедупликация на уровне базы данных

Самый надёжный подход использует твою базу данных для отслеживания обработанных событий.

### Паттерн 1: таблица обработанных событий

```sql
CREATE TABLE processed_webhook_events (
  event_id VARCHAR(255) PRIMARY KEY,
  event_type VARCHAR(100),
  processed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  payload JSONB
);
```

```javascript
async function handleWebhook(event) {
  const eventId = event.id;
  
  // Проверяем, обработано ли уже событие
  const existing = await db.query(
    'SELECT 1 FROM processed_webhook_events WHERE event_id = $1',
    [eventId]
  );
  
  if (existing.rows.length > 0) {
    console.log(`Event ${eventId} already processed, skipping`);
    return { status: 'duplicate' };
  }
  
  // Обрабатываем событие
  await processEvent(event);
  
  // Отмечаем как обработанное
  await db.query(
    'INSERT INTO processed_webhook_events (event_id, event_type, payload) VALUES ($1, $2, $3)',
    [eventId, event.type, event]
  );
  
  return { status: 'processed' };
}
```

### Паттерн 2: транзакционная обработка

Для критичных операций используй транзакции базы данных:

```javascript
async function handlePaymentWebhook(event) {
  const eventId = event.id;
  
  await db.transaction(async (trx) => {
    // Блокировка для предотвращения гонок
    const existing = await trx.query(
      'SELECT 1 FROM processed_webhook_events WHERE event_id = $1 FOR UPDATE SKIP LOCKED',
      [eventId]
    );
    
    if (existing.rows.length > 0) {
      return; // Уже обработано
    }
    
    // Обрабатываем платёж
    await trx.query(
      'UPDATE orders SET status = $1 WHERE payment_intent_id = $2',
      ['paid', event.data.object.id]
    );
    
    // Фиксируем, что событие обработано
    await trx.query(
      'INSERT INTO processed_webhook_events (event_id, event_type) VALUES ($1, $2)',
      [eventId, event.type]
    );
  });
}
```

### Паттерн 3: ключи идемпотентности для побочных эффектов

Для операций с внешними побочными эффектами (письма, вызовы API) используй ключи идемпотентности:

```javascript
async function sendOrderConfirmation(orderId, eventId) {
  // Используем ID события как ключ идемпотентности
  const idempotencyKey = `order-confirmation-${orderId}-${eventId}`;
  
  const alreadySent = await redis.get(idempotencyKey);
  if (alreadySent) {
    console.log('Confirmation already sent');
    return;
  }
  
  await emailService.send({
    to: order.email,
    template: 'order-confirmation',
    data: order
  });
  
  // Отмечаем как отправленное с TTL (например, 7 дней)
  await redis.set(idempotencyKey, '1', 'EX', 7 * 24 * 60 * 60);
}
```

## Обработка гонок

Когда несколько экземпляров твоего приложения одновременно получают один и тот же webhook:

### Используй ограничения базы данных

```sql
-- Первичный ключ предотвращает дублирование вставок
INSERT INTO processed_webhook_events (event_id, event_type)
VALUES ($1, $2)
ON CONFLICT (event_id) DO NOTHING
RETURNING event_id;
```

```javascript
const result = await db.query(
  'INSERT INTO processed_webhook_events (event_id) VALUES ($1) ON CONFLICT DO NOTHING RETURNING event_id',
  [eventId]
);

if (result.rows.length === 0) {
  // Другой экземпляр уже обработал это событие
  return;
}

// Мы выиграли гонку — обрабатываем событие
await processEvent(event);
```

### Используй распределённые блокировки

Для сложной обработки, которую нельзя выполнить в транзакции:

```javascript
const lock = await redis.set(
  `webhook-lock:${eventId}`,
  '1',
  'NX', // Устанавливаем, только если ключа нет
  'EX', 300 // Истекает через 5 минут
);

if (!lock) {
  console.log('Another instance is processing this event');
  return;
}

try {
  await processEvent(event);
} finally {
  await redis.del(`webhook-lock:${eventId}`);
}
```

## Очистка и хранение

Не храни обработанные события вечно:

```sql
-- Удаляем события старше 30 дней
DELETE FROM processed_webhook_events
WHERE processed_at < NOW() - INTERVAL '30 days';
```

Или используй TTL в Redis:

```javascript
await redis.set(`processed:${eventId}`, '1', 'EX', 30 * 24 * 60 * 60);
```

## Тестирование идемпотентности

Всегда проверяй, что твои обработчики идемпотентны:

```javascript
test('handles duplicate events idempotently', async () => {
  const event = createTestEvent('payment_intent.succeeded');
  
  // Обрабатываем событие дважды
  await handleWebhook(event);
  await handleWebhook(event);
  
  // Проверяем, что побочные эффекты произошли один раз
  const orders = await db.query('SELECT * FROM orders WHERE payment_id = $1', [event.data.object.id]);
  expect(orders.rows.length).toBe(1);
  
  const emails = emailMock.getSentEmails();
  expect(emails.length).toBe(1);
});
```
