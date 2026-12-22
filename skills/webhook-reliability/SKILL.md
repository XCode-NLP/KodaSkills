---
name: webhook-reliability
description: "Лучшие практики надёжной обработки webhook: последовательность «проверка подписи → разбор → идемпотентная обработка», идемпотентность, обработка ошибок, повторные попытки, события вне очереди и повторная доставка, особенности Express, Next.js и FastAPI. Используй при реализации обработчика webhook, настройке retry-логики, разборе дублей и out-of-order событий или отладке проблем с raw body и порядком middleware."
license: MIT
metadata:
  author: hookdeck
  source: https://github.com/hookdeck/webhook-skills
  version: "0.1.0"
  tags: [webhook, идемпотентность, express, nextjs, fastapi]
---

# Надёжная обработка webhook

Адаптировано из [webhook-handler-patterns](https://github.com/hookdeck/webhook-skills/tree/main/skills/webhook-handler-patterns).

**Не считай webhook обработанным, пока не проверена подпись, не выполнена дедупликация и не обеспечена устойчивость к повторам и событиям вне очереди.**

## Когда использовать этот навык

- Нужно соблюсти правильный порядок обработки webhook: проверка → разбор → идемпотентная обработка.
- Ты реализуешь идемпотентные обработчики webhook.
- Ты обрабатываешь ошибки и настраиваешь поведение повторных попыток.
- События приходят вне очереди или повторно после сбоя.
- Ты разбираешься с особенностями фреймворков: raw body, порядок middleware.
- Ты строишь webhook-инфраструктуру, готовую к эксплуатации.

## Ресурсы

### Последовательность обработчика

- [references/handler-sequence.md](references/handler-sequence.md) — сначала проверь, затем разбери, потом обработай идемпотентно.

### Лучшие практики

- [references/idempotency.md](references/idempotency.md) — предотвращение повторной обработки.
- [references/error-handling.md](references/error-handling.md) — коды ответов, логирование, очереди недоставленных сообщений.
- [references/retry-logic.md](references/retry-logic.md) — расписания повторных попыток провайдеров, паттерны backoff.
- [references/ordering.md](references/ordering.md) — безопасная обработка событий вне очереди и повторной доставки.

### Руководства по фреймворкам

- [references/frameworks/express.md](references/frameworks/express.md) — паттерны и подводные камни Express.js.
- [references/frameworks/nextjs.md](references/frameworks/nextjs.md) — паттерны Next.js App Router.
- [references/frameworks/fastapi.md](references/frameworks/fastapi.md) — паттерны FastAPI/Python.

## Краткая справка

### Последовательность обработчика

1. **Сначала проверь подпись** — используй raw body; отклоняй невалидные запросы с 4xx.
2. **Затем разбери payload** — после проверки разбери его или создай объект события.
3. **Обработай идемпотентно** — проверь ID события, затем обработай; возвращай 2xx для дубликатов.

Подробности и ссылки на паттерны проверки и идемпотентности провайдеров — в [references/handler-sequence.md](references/handler-sequence.md).

### Коды ответов

| Код | Значение | Поведение провайдера |
|------|---------|-------------------|
| `2xx` | Успех | Без повтора |
| `4xx` | Ошибка клиента | Обычно без повтора (кроме 429) |
| `5xx` | Ошибка сервера | Повтор с backoff |
| `429` | Превышен лимит запросов | Повтор после задержки |

### Чек-лист идемпотентности

1. Извлеки уникальный ID события из payload.
2. Проверь, было ли событие уже обработано.
3. Обработай событие в транзакции.
4. Сохрани ID события после успешной обработки.
5. Возвращай успех для дубликатов событий.

## Связанные навыки

- [stripe-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/stripe-webhooks) — обработка платёжных webhook Stripe.
- [shopify-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/shopify-webhooks) — обработка webhook Shopify для электронной коммерции.
- [github-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/github-webhooks) — обработка webhook репозиториев GitHub.
- [resend-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/resend-webhooks) — обработка email-webhook Resend.
- [chargebee-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/chargebee-webhooks) — обработка webhook Chargebee для выставления счетов.
- [clerk-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/clerk-webhooks) — обработка webhook аутентификации Clerk.
- [elevenlabs-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/elevenlabs-webhooks) — обработка webhook ElevenLabs.
- [openai-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/openai-webhooks) — обработка webhook OpenAI.
- [paddle-webhooks](https://github.com/hookdeck/webhook-skills/tree/main/skills/paddle-webhooks) — обработка webhook Paddle для биллинга.
- [hookdeck-event-gateway](https://github.com/hookdeck/webhook-skills/tree/main/skills/hookdeck-event-gateway) — инфраструктура для webhook, заменяющая очередь: гарантированная доставка, автоматические повторы, replay, rate limiting и наблюдаемость для твоих обработчиков webhook.
