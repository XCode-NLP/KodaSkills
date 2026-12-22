# Паттерны webhook для FastAPI

## Критичная проблема: доступ к raw body

FastAPI обычно разбирает JSON автоматически, но проверка подписи требует доступа к сырому, неразобранному телу.

### Неправильный подход

```python
from fastapi import FastAPI, Request

app = FastAPI()

# НЕПРАВИЛЬНО — автоматический разбор теряет raw body
@app.post("/webhooks/stripe")
async def webhook(payload: dict):  # Уже разобрано, подпись проверить нельзя
    # Слишком поздно — тело уже разобрано
    pass
```

### Правильный подход

Используй объект `Request` напрямую, чтобы получить доступ к raw body:

```python
from fastapi import FastAPI, Request, HTTPException
import stripe

app = FastAPI()

@app.post("/webhooks/stripe")
async def webhook(request: Request):
    # Получаем raw body для проверки подписи
    raw_body = await request.body()

    # Получаем заголовки
    signature = request.headers.get("stripe-signature")

    try:
        # Проверяем и разбираем
        event = stripe.Webhook.construct_event(
            raw_body,
            signature,
            webhook_secret
        )
        return {"received": True}
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))
```

## Паттерн 1: зависимость для проверки

Создай повторно используемую зависимость для проверки webhook:

```python
from fastapi import Request, HTTPException, Depends
from typing import Annotated

async def verify_stripe_signature(request: Request) -> bytes:
    """Зависимость, которая проверяет подпись Stripe и возвращает raw body."""
    raw_body = await request.body()
    signature = request.headers.get("stripe-signature")

    if not signature:
        raise HTTPException(status_code=401, detail="Missing signature")

    try:
        stripe.Webhook.construct_event(
            raw_body,
            signature,
            stripe_webhook_secret
        )
        return raw_body
    except stripe.error.SignatureVerificationError:
        raise HTTPException(status_code=401, detail="Invalid signature")

# Используем зависимость
@app.post("/webhooks/stripe")
async def stripe_webhook(
    raw_body: Annotated[bytes, Depends(verify_stripe_signature)]
):
    # Подпись уже проверена, безопасно разбираем
    event = json.loads(raw_body)
    # Обрабатываем событие...
    return {"received": True}
```

## Паттерн 2: класс middleware для проверки

```python
from fastapi import Request, HTTPException
import hmac
import hashlib
import base64

class WebhookVerifier:
    def __init__(self, secret: str, header_name: str, hash_type: str = "sha256"):
        self.secret = secret
        self.header_name = header_name
        self.hash_type = hash_type

    async def __call__(self, request: Request) -> bytes:
        raw_body = await request.body()
        signature = request.headers.get(self.header_name)

        if not signature:
            raise HTTPException(status_code=401, detail="Missing signature")

        # Разбираем заголовок подписи (может содержать timestamp)
        # Формат: t=timestamp,v1=signature
        if "," in signature:
            parts = dict(part.split("=") for part in signature.split(","))
            timestamp = parts.get("t", "")
            sig = parts.get("v1", "")
            signed_payload = f"{timestamp}.{raw_body.decode()}"
        else:
            sig = signature
            signed_payload = raw_body.decode()

        # Вычисляем ожидаемую подпись
        expected = hmac.new(
            self.secret.encode(),
            signed_payload.encode(),
            getattr(hashlib, self.hash_type)
        ).hexdigest()

        # Учитываем варианты формата подписи
        if sig.startswith("sha256="):
            expected = f"sha256={expected}"
        elif sig.endswith("=") and len(sig) % 4 == 0:
            # Формат Base64 (например, Shopify)
            expected = base64.b64encode(
                hmac.new(
                    self.secret.encode(),
                    signed_payload.encode(),
                    getattr(hashlib, self.hash_type)
                ).digest()
            ).decode()

        if not hmac.compare_digest(sig, expected):
            raise HTTPException(status_code=401, detail="Invalid signature")

        return raw_body

# Создаём верификаторы для разных провайдеров
verify_stripe = WebhookVerifier(
    secret=stripe_webhook_secret,
    header_name="stripe-signature"
)

verify_shopify = WebhookVerifier(
    secret=shopify_webhook_secret,
    header_name="x-shopify-hmac-sha256"
)

verify_github = WebhookVerifier(
    secret=github_webhook_secret,
    header_name="x-hub-signature-256"
)
```

## Async-обработка с Background Tasks

Используй фоновые задачи FastAPI для длительной обработки:

```python
from fastapi import BackgroundTasks

@app.post("/webhooks/stripe")
async def stripe_webhook(
    request: Request,
    background_tasks: BackgroundTasks,
    raw_body: Annotated[bytes, Depends(verify_stripe)]
):
    event = json.loads(raw_body)

    # Добавляем в фоновые задачи
    background_tasks.add_task(process_event, event)

    # Сразу возвращаем ответ
    return {"received": True}

async def process_event(event: dict):
    """Обрабатывает событие webhook (выполняется в фоне)."""
    if event["type"] == "payment_intent.succeeded":
        await handle_payment_success(event["data"]["object"])
    elif event["type"] == "customer.subscription.created":
        await handle_subscription_created(event["data"]["object"])

async def handle_payment_success(payment_intent: dict):
    """Фоновая задача обработки успешного платежа."""
    # Долгая операция
    await update_database(payment_intent)
    await send_confirmation_email(payment_intent)

async def handle_subscription_created(subscription: dict):
    """Фоновая задача обработки новой подписки."""
    await provision_access(subscription)
```

## Паттерн 3: очередь задач (Celery)

Для продакшена используй Celery или похожую очередь задач:

```python
from celery import Celery

celery = Celery('tasks', broker='redis://localhost:6379/0')

@app.post("/webhooks/stripe")
async def stripe_webhook(
    raw_body: Annotated[bytes, Depends(verify_stripe)]
):
    event = json.loads(raw_body)

    # Ставим в очередь на асинхронную обработку
    process_webhook_task.delay(event)

    return {"received": True}

@celery.task
def process_webhook_task(event: dict):
    """Обрабатываем в воркере."""
    if event["type"] == "payment_intent.succeeded":
        # Долгая операция
        update_database(event["data"]["object"])
        send_confirmation_email(event["data"]["object"])
```

## Middleware для логирования

```python
from fastapi import Request
import time
import logging

logger = logging.getLogger(__name__)

@app.middleware("http")
async def log_webhooks(request: Request, call_next):
    if request.url.path.startswith("/webhooks"):
        start_time = time.time()

        # Логируем входящий webhook
        logger.info(
            "Webhook received",
            extra={
                "path": request.url.path,
                "method": request.method,
                "headers": dict(request.headers),
            }
        )

        response = await call_next(request)

        # Логируем результат
        duration = time.time() - start_time
        logger.info(
            "Webhook completed",
            extra={
                "path": request.url.path,
                "status": response.status_code,
                "duration_ms": duration * 1000,
            }
        )

        return response

    return await call_next(request)
```

## Полный пример

```python
from fastapi import FastAPI, Request, HTTPException, BackgroundTasks, Depends
from typing import Annotated
import stripe
import json
import os

app = FastAPI()

STRIPE_SECRET_KEY = os.getenv("STRIPE_SECRET_KEY")
STRIPE_WEBHOOK_SECRET = os.getenv("STRIPE_WEBHOOK_SECRET")

stripe.api_key = STRIPE_SECRET_KEY

async def verify_stripe_signature(request: Request) -> bytes:
    """Проверяет подпись webhook Stripe."""
    raw_body = await request.body()
    signature = request.headers.get("stripe-signature")

    if not signature:
        raise HTTPException(status_code=401, detail="Missing signature")

    try:
        stripe.Webhook.construct_event(
            raw_body,
            signature,
            STRIPE_WEBHOOK_SECRET
        )
        return raw_body
    except stripe.error.SignatureVerificationError as e:
        raise HTTPException(status_code=401, detail="Invalid signature")

@app.post("/webhooks/stripe")
async def stripe_webhook(
    background_tasks: BackgroundTasks,
    raw_body: Annotated[bytes, Depends(verify_stripe_signature)]
):
    event = json.loads(raw_body)

    # Обрабатываем конкретные события
    if event["type"] == "payment_intent.succeeded":
        background_tasks.add_task(
            handle_payment_success,
            event["data"]["object"]
        )
    elif event["type"] == "customer.subscription.created":
        background_tasks.add_task(
            handle_subscription_created,
            event["data"]["object"]
        )

    return {"received": True}

async def handle_payment_success(payment_intent: dict):
    """Обрабатывает успешный платёж."""
    print(f"Payment succeeded: {payment_intent['id']}")
    # Выполняем заказ, отправляем письмо и т. д.

async def handle_subscription_created(subscription: dict):
    """Обрабатывает новую подписку."""
    print(f"Subscription created: {subscription['id']}")
    # Выдаём доступ, отправляем приветственное письмо и т. д.

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
```

## Тестирование

### Тестирование с TestClient

```python
# test_webhooks.py
from fastapi.testclient import TestClient
from app import app
import json
import hmac
import hashlib
import time

client = TestClient(app)

def generate_stripe_signature(payload: str, secret: str) -> str:
    timestamp = int(time.time())
    signed_payload = f"{timestamp}.{payload}"
    signature = hmac.new(
        secret.encode(),
        signed_payload.encode(),
        hashlib.sha256
    ).hexdigest()
    return f"t={timestamp},v1={signature}"

def test_valid_webhook():
    payload = json.dumps({
        "id": "evt_test",
        "type": "payment_intent.succeeded",
        "data": {"object": {"id": "pi_test"}}
    })

    signature = generate_stripe_signature(payload, "whsec_test")

    response = client.post(
        "/webhooks/stripe",
        content=payload,
        headers={
            "stripe-signature": signature,
            "content-type": "application/json"
        }
    )

    assert response.status_code == 200
    assert response.json() == {"received": True}

def test_invalid_signature():
    response = client.post(
        "/webhooks/stripe",
        content="{}",
        headers={
            "stripe-signature": "invalid",
            "content-type": "application/json"
        }
    )

    assert response.status_code == 401
```
