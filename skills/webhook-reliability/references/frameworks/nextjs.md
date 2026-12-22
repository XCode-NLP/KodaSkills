# Паттерны webhook для Next.js

## App Router (Next.js 13+)

App Router в Next.js использует стандартные Web API `Request` и `Response`. Доступ к raw body для проверки подписи выполняется прямо.

### Базовый маршрут webhook

```typescript
// app/webhooks/stripe/route.ts
import { NextRequest, NextResponse } from 'next/server';
import Stripe from 'stripe';

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!);

export async function POST(request: NextRequest) {
  // Получаем raw body как текст (для проверки подписи)
  const body = await request.text();

  // Получаем заголовки
  const signature = request.headers.get('stripe-signature')!;

  try {
    // Проверяем и обрабатываем...
    const event = stripe.webhooks.constructEvent(
      body,
      signature,
      process.env.STRIPE_WEBHOOK_SECRET!
    );

    return NextResponse.json({ received: true });
  } catch (err) {
    return NextResponse.json(
      { error: 'Invalid signature' },
      { status: 400 }
    );
  }
}
```

### Получение raw body: разные методы

В Next.js App Router доступ к телу запроса можно получить разными способами:

```typescript
// Как текст (строка)
const bodyText = await request.text();

// Как байты (ArrayBuffer)
const bodyBuffer = await request.arrayBuffer();

// Как JSON (разобранный — НЕ используй для проверки подписи)
const bodyJson = await request.json();
```

Для проверки подписи используй `text()` или `arrayBuffer()`, чтобы получить raw bytes.

## Конфигурация рантайма

### Рантайм Node.js (рекомендуется)

Некоторые SDK и операции (например, построение HMAC) требуют API Node.js:

```typescript
// Принудительно используем рантайм Node.js (не Edge)
export const runtime = 'nodejs';

// Отключаем лимит размера тела для больших payload
export const config = {
  api: {
    bodyParser: false,
  },
};
```

### Рантайм Edge

Edge-рантайм поддерживает Web Crypto API:

```typescript
// Edge-совместимая проверка подписи
async function verifySignature(payload: string, signature: string, secret: string) {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign']
  );

  const signatureBytes = await crypto.subtle.sign(
    'HMAC',
    key,
    encoder.encode(payload)
  );

  const expectedSignature = Array.from(new Uint8Array(signatureBytes))
    .map(b => b.toString(16).padStart(2, '0'))
    .join('');

  return signature === expectedSignature;
}
```

## Важные особенности

### 1. Body доступен только один раз

В Next.js тело запроса можно прочитать только один раз:

```typescript
// НЕПРАВИЛЬНО
const body = await request.json(); // Поглощает тело
const rawBody = await request.text(); // Возвращает пустую строку!

// ПРАВИЛЬНО
const rawBody = await request.text();
const body = JSON.parse(rawBody); // Затем разбираем вручную
```

### 2. Методы API-маршрутов

App Router использует именованные экспорты для HTTP-методов:

```typescript
// app/webhooks/stripe/route.ts

// Обрабатывает POST-запросы
export async function POST(request: Request) {
  // Логика webhook
}

// Обрабатывает GET-запросы
export async function GET(request: Request) {
  // Проверки состояния и т. п.
}

// Для webhook нужен только POST
```

### 3. Асинхронная обработка

Next.js может завершить процесс раньше времени при развёртывании в serverless:

```typescript
export async function POST(request: NextRequest) {
  const body = await request.text();

  // Проверяем подпись
  const event = verifyAndParse(body, request.headers);

  // Быстро возвращаем ответ
  const response = NextResponse.json({ received: true });

  // Обрабатываем асинхронно (не блокирует ответ)
  processInBackground(event);

  return response;
}
```

## Полный пример

```typescript
// app/webhooks/stripe/route.ts
import { NextRequest, NextResponse } from 'next/server';
import Stripe from 'stripe';
import { headers } from 'next/headers';

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!);

export const runtime = 'nodejs';

export async function POST(request: NextRequest) {
  // Получаем raw body для проверки подписи
  const body = await request.text();
  const headersList = headers();
  const signature = headersList.get('stripe-signature');

  if (!signature) {
    return NextResponse.json(
      { error: 'No signature provided' },
      { status: 400 }
    );
  }

  let event: Stripe.Event;

  try {
    // Проверяем подпись
    event = stripe.webhooks.constructEvent(
      body,
      signature,
      process.env.STRIPE_WEBHOOK_SECRET!
    );
  } catch (err) {
    console.error('Webhook signature verification failed:', err);
    return NextResponse.json(
      { error: 'Invalid signature' },
      { status: 400 }
    );
  }

  // Разбираем событие
  console.log(`Processing ${event.type} (${event.id})`);

  try {
    // Обрабатываем конкретные события
    switch (event.type) {
      case 'payment_intent.succeeded':
        const paymentIntent = event.data.object as Stripe.PaymentIntent;
        await fulfillOrder(paymentIntent);
        break;

      case 'customer.subscription.created':
        const subscription = event.data.object as Stripe.Subscription;
        await provisionAccess(subscription);
        break;

      default:
        console.log(`Unhandled event type: ${event.type}`);
    }

    return NextResponse.json({ received: true });
  } catch (err) {
    console.error('Error processing webhook:', err);

    // Возвращаем 500, чтобы провайдер повторил попытку
    return NextResponse.json(
      { error: 'Processing failed' },
      { status: 500 }
    );
  }
}

// Методы обработки
async function fulfillOrder(paymentIntent: Stripe.PaymentIntent) {
  // Логика выполнения заказа
}

async function provisionAccess(subscription: Stripe.Subscription) {
  // Логика выдачи доступа
}
```

## Pages Router (Next.js 12 и ранее)

Для Pages Router отключи разбор тела:

```typescript
// pages/api/webhooks/stripe.ts
import type { NextApiRequest, NextApiResponse } from 'next';
import Stripe from 'stripe';
import { buffer } from 'micro';

const stripe = new Stripe(process.env.STRIPE_SECRET_KEY!);

// Отключаем разбор тела, чтобы получить raw body
export const config = {
  api: {
    bodyParser: false,
  },
};

export default async function handler(
  req: NextApiRequest,
  res: NextApiResponse
) {
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed' });
  }

  // Получаем raw body с помощью micro
  const body = await buffer(req);
  const signature = req.headers['stripe-signature'] as string;

  try {
    const event = stripe.webhooks.constructEvent(
      body,
      signature,
      process.env.STRIPE_WEBHOOK_SECRET!
    );

    // Обрабатываем событие...

    res.status(200).json({ received: true });
  } catch (err) {
    res.status(400).json({ error: 'Invalid signature' });
  }
}
```

## Структура проекта

```
app/
└── webhooks/
    └── [provider]/
        └── route.ts
```

Или для нескольких провайдеров:

```
app/
└── webhooks/
    ├── stripe/
    │   └── route.ts
    ├── shopify/
    │   └── route.ts
    └── github/
        └── route.ts
```

## Тестирование

### Тестирование с Jest

```typescript
// app/webhooks/stripe/route.test.ts
import { POST } from './route';
import { NextRequest } from 'next/server';

describe('Stripe webhook', () => {
  it('should accept valid webhook', async () => {
    const payload = JSON.stringify({
      id: 'evt_test',
      type: 'payment_intent.succeeded',
      data: { object: { id: 'pi_test' } }
    });

    const request = new NextRequest('http://localhost/webhooks/stripe', {
      method: 'POST',
      body: payload,
      headers: {
        'stripe-signature': 'valid-signature',
        'content-type': 'application/json'
      }
    });

    const response = await POST(request);
    expect(response.status).toBe(200);
  });
});
```
