# Паттерны webhook для Express.js

## Критичная проблема: разбор тела

Проверка подписи webhook требует **сырого**, неразобранного тела. Стандартный JSON-парсер в Express.js преобразует тело до того, как ты сможешь его проверить.

### Неправильный подход

```javascript
// НЕПРАВИЛЬНО — тело уже разобрано к моменту вызова обработчика
app.use(express.json());

app.post('/webhooks/stripe', (req, res) => {
  // req.body — объект, а не сырые байты
  const signature = req.headers['stripe-signature'];
  
  try {
    // ОШИБКА — это разобранный JSON
    stripe.webhooks.constructEvent(req.body, signature, secret);
  } catch (err) {
    return res.status(400).send('Invalid signature');
  }
});
```

### Правильный подход

Используй `express.raw()` для маршрутов webhook:

```javascript
// Маршрут webhook с raw body — ПЕРВЫМ
app.post('/webhooks/stripe',
  express.raw({ type: 'application/json' }),
  (req, res) => {
    // req.body — это Buffer
    const signature = req.headers['stripe-signature'];
    
    try {
      // Работает — сырые байты
      const event = stripe.webhooks.constructEvent(req.body, signature, secret);
      res.json({ received: true });
    } catch (err) {
      return res.status(400).send('Invalid signature');
    }
  }
);

// Глобальный JSON-парсер — ПОСЛЕ (для остальных маршрутов)
app.use(express.json());
```

## Паттерн 1: middleware для конкретного маршрута

Используй `express.raw()` только на маршрутах webhook:

```javascript
const express = require('express');
const app = express();

// Маршруты webhook с raw body (объявлены ПЕРВЫМИ)
app.post('/webhooks/stripe',
  express.raw({ type: 'application/json' }),
  handleStripeWebhook
);

app.post('/webhooks/shopify',
  express.raw({ type: 'application/json' }),
  handleShopifyWebhook
);

// Глобальные middleware (объявлены ПОСЛЕ webhook)
app.use(express.json());

// Обычные API-маршруты
app.post('/api/orders', (req, res) => {
  // req.body уже разобран как JSON
});
```

## Паттерн 2: условный разбор тела

Пропускай разбор JSON для маршрутов webhook:

```javascript
// Собственный middleware, который пропускает разбор JSON для webhook
app.use((req, res, next) => {
  if (req.path.startsWith('/webhooks')) {
    // Не разбираем тела webhook
    next();
  } else {
    express.json()(req, res, next);
  }
});

// Маршруты webhook сами разбирают тело
app.post('/webhooks/stripe',
  express.raw({ type: 'application/json' }),
  handleStripeWebhook
);
```

## Паттерн 3: отдельный роутер

Создай отдельный роутер для маршрутов webhook:

```javascript
const webhookRouter = express.Router();

// Все маршруты webhook используют raw body
webhookRouter.use(express.raw({ type: 'application/json' }));

webhookRouter.post('/stripe', handleStripeWebhook);
webhookRouter.post('/shopify', handleShopifyWebhook);
webhookRouter.post('/github', handleGithubWebhook);

// Монтируем роутер webhook ДО глобального JSON-парсера
app.use('/webhooks', webhookRouter);

// Глобальный парсер для всего остального
app.use(express.json());
```

## Обработка Content-Type

Разные провайдеры отправляют разные content type. По умолчанию `express.raw()` работает только с подходящими типами:

```javascript
// Перехватывает только application/json
express.raw({ type: 'application/json' })

// Перехватывает все content type
express.raw({ type: '*/*' })

// Перехватывает несколько типов
express.raw({ type: ['application/json', 'text/plain'] })
```

## Лимиты тела

Express.js по умолчанию ограничивает тело запроса значением 100 КБ. Для больших payload:

```javascript
// Увеличиваем лимит
app.use(express.json({ limit: '5mb' }));
app.use(express.raw({ type: 'application/json', limit: '5mb' }));
```

## Обработка ошибок

```javascript
app.post('/webhooks/stripe',
  express.raw({ type: 'application/json' }),
  async (req, res, next) => {
    try {
      const event = stripe.webhooks.constructEvent(
        req.body,
        req.headers['stripe-signature'],
        secret
      );
      
      await processEvent(event);
      res.json({ received: true });
    } catch (err) {
      // Передаём ошибку обработчику Express
      next(err);
    }
  }
);

// Обработчик ошибок для webhook
app.use((err, req, res, next) => {
  console.error('Webhook error:', err);
  res.status(400).json({
    error: 'Webhook processing failed',
    // Не раскрываем внутренние ошибки
    message: process.env.NODE_ENV === 'development' ? err.message : undefined
  });
});
```

## Полный пример

```javascript
const express = require('express');
const Stripe = require('stripe');

const app = express();
const stripe = new Stripe(process.env.STRIPE_SECRET_KEY);

// Маршруты webhook (raw body, объявлены первыми)
app.post('/webhooks/stripe',
  express.raw({ type: 'application/json' }),
  async (req, res) => {
    const signature = req.headers['stripe-signature'];
    
    try {
      const event = stripe.webhooks.constructEvent(
        req.body,
        signature,
        process.env.STRIPE_WEBHOOK_SECRET
      );
      
      // Обрабатываем событие
      switch (event.type) {
        case 'payment_intent.succeeded':
          await handlePaymentSuccess(event.data.object);
          break;
        case 'customer.subscription.created':
          await handleSubscriptionCreated(event.data.object);
          break;
      }
      
      // Быстро подтверждаем
      res.json({ received: true });
      
      // При необходимости обрабатываем асинхронно
      processWebhookAsync(event).catch(console.error);
      
    } catch (err) {
      console.error('Webhook error:', err.message);
      return res.status(400).send(`Webhook Error: ${err.message}`);
    }
  }
);

// Глобальные middleware (после webhook)
app.use(express.json());

// Обычные маршруты
app.get('/health', (req, res) => res.send('OK'));

// Обработчик ошибок
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: 'Internal server error' });
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => console.log(`Server running on port ${PORT}`));
```

## Тестирование

### Тестирование с supertest

```javascript
const request = require('supertest');
const app = require('./app');
const crypto = require('crypto');

describe('Stripe Webhook', () => {
  it('should accept valid webhook', async () => {
    const payload = JSON.stringify({
      id: 'evt_test',
      type: 'payment_intent.succeeded',
      data: { object: { id: 'pi_test' } }
    });
    
    const signature = generateStripeSignature(payload, webhookSecret);
    
    const response = await request(app)
      .post('/webhooks/stripe')
      .set('stripe-signature', signature)
      .set('Content-Type', 'application/json')
      .send(payload);
    
    expect(response.status).toBe(200);
    expect(response.body.received).toBe(true);
  });
  
  it('should reject invalid signature', async () => {
    const response = await request(app)
      .post('/webhooks/stripe')
      .set('stripe-signature', 'invalid-signature')
      .set('Content-Type', 'application/json')
      .send('{}');
    
    expect(response.status).toBe(400);
  });
});

function generateStripeSignature(payload, secret) {
  const timestamp = Math.floor(Date.now() / 1000);
  const signedPayload = `${timestamp}.${payload}`;
  const signature = crypto
    .createHmac('sha256', secret)
    .update(signedPayload)
    .digest('hex');
  
  return `t=${timestamp},v1=${signature}`;
}
```
