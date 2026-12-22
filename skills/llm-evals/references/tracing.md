# Трассировка приложения

Этот справочник показывает, как инструментировать AI-приложение через трассировку DeepEval: добавлять spans, фиксировать входы и выходы, задавать типы, теги и метаданные.

Трасса — сквозное выполнение. Spans — её компоненты: вызовы моделей, поиск, инструменты и агентские циклы.

## Главные правила

1. Инструментируй только AI-компоненты: `llm`, `retriever`, `tool`, `agent`. Не трассируй обычные web-серверы, CRUD и инфраструктуру.
2. Сначала ищи нативную интеграцию DeepEval для фреймворка, модели, агентского SDK или векторной базы.
3. Прочитай документацию именно для обнаруженной интеграции и используемой версии. Не полагайся на память о её API.
4. Нативную интеграцию применяй первой. Ручной `@observe` оставляй для неподдерживаемых компонентов и внешних границ приложения.
5. Не трассируй секреты, ключи, учётные данные и необработанные чувствительные данные.

Если цель не содержит LLM, агентского цикла, поиска или инструментов, этот сценарий не применим.

## Минимальная трасса

Используй ручную обёртку, когда нативной интеграции нет или когда она обрамляет запуск, уже инструментированный интеграцией:

```python
from deepeval.tracing import observe, update_current_trace


@observe()
def run_my_ai_app(user_input: str):
    output = my_ai_app(user_input)
    update_current_trace(input=user_input, output=output)
    return output
```

По умолчанию имя трассы совпадает с именем функции. Не задавай собственное `name=` без веской причины: имя функции обычно лучше служит якорем при итерациях.

## Выбор интеграции

Перед написанием кода определи:

- фреймворк и его версию;
- модель или SDK провайдера;
- агентский SDK;
- векторную базу;
- уже установленный OpenTelemetry;
- место, где вызывается реальное AI-приложение.

Типичные варианты интеграции:

- LangGraph и LangChain;
- OpenAI Agents и OpenAI SDK;
- Anthropic SDK;
- LlamaIndex;
- Pydantic AI;
- CrewAI;
- Google ADK;
- Strands и AgentCore;
- Hugging Face;
- Azure OpenAI, Bedrock, Vertex AI, Gemini, Grok, OpenRouter, LiteLLM, Ollama, vLLM, LM Studio, Portkey, DeepSeek, Moonshot;
- Chroma, Elasticsearch, PGVector, Qdrant, Weaviate, Cognee.

Наличие в этом списке не означает, что интеграция доступна в установленной версии. Если после проверки документации подходящей интеграции нет, используй ручную инструментировку.

Для LangGraph, например, сначала используй предусмотренный интеграцией callback-механизм, а не оборачивай весь граф вручную. Ручной span при этом допустим для внешней функции приложения или неподдерживаемого узла.

Этот справочник посвящён трассировке DeepEval SDK. Не подменяй её самостоятельной настройкой сырого OpenTelemetry.

## Типы spans

Для ручной инструментировки используй осмысленный `type`:

- `type="llm"` — прямой вызов модели;
- `type="retriever"` — retrieval, векторный поиск или поиск документов;
- `type="tool"` — вызов инструмента или функции агентом;
- `type="agent"` — точка входа агента, планирование или агентский цикл.

Тип помогает подбирать метрики и разбирать трассу. Не используй только общий `@observe()` для всех компонентов, если их роли различаются.

## Вызовы модели

LLM-spans важнее всего заполнять корректно. Если приложение вызывает модель напрямую, наблюдай эту функцию как `type="llm"` и по возможности сохраняй вход и выход как массивы сообщений.

```python
from deepeval.tracing import observe, update_current_span


@observe(type="llm")
def call_model(messages: list[dict]) -> str:
    response = client.chat.completions.create(
        model="gpt-4.1",
        messages=messages,
    )
    output = response.choices[0].message.content
    update_current_span(
        input=messages,
        output=[{"role": "assistant", "content": output}],
    )
    return output
```

Если сообщения недоступны, зафиксируй prompt и ответ:

```python
@observe(type="llm")
def call_model(prompt: str) -> str:
    output = llm.invoke(prompt)
    update_current_span(input=prompt, output=output)
    return output
```

Не записывай заголовки авторизации, ключи API и содержимое служебных секретов.

## Поиск и инструменты

Retriever-span фиксирует запрос и найденные документы:

```python
from deepeval.tracing import observe, update_current_span


@observe(type="retriever")
def retrieve_context(query: str):
    documents = retriever.invoke(query)
    update_current_span(input=query, output=documents)
    return documents
```

Tool-span фиксирует вызов внешнего инструмента:

```python
@observe(type="tool")
def lookup_order(order_id: str):
    result = orders_api.lookup(order_id)
    update_current_span(input={"order_id": order_id}, output=result)
    return result
```

Если ответ содержит платёжные, медицинские, персональные или иные чувствительные данные, сохраняй только безопасные поля, необходимые для диагностики.

## Теги и метаданные

Теги и метаданные не запускают оценку сами по себе. Они помогают:

- группировать трассы;
- находить закономерности сбоев;
- предлагать исправления, которые не видны из одной метрики;
- улучшать следующие наборы и метрики.

### Теги

Теги относятся к трассам, а не к отдельным spans:

```python
from deepeval.tracing import observe, update_current_trace


@observe(type="agent")
def run_my_ai_app(user_input: str):
    update_current_trace(tags=["rag", "support-chat"])
    return my_ai_app(user_input)
```

### Метаданные трассы

На уровне трассы сохраняй контекст запроса, сессии или приложения:

```python
update_current_trace(
    metadata={
        "user_tier": "enterprise",
        "app_version": "1.2.3",
        "route": "refund_flow",
    }
)
```

### Метаданные span

На уровне span сохраняй факты, полезные для диагностики компонента:

```python
@observe(type="retriever")
def retrieve_context(query: str):
    documents = retriever.invoke(query)
    update_current_span(
        input=query,
        output=documents,
        metadata={
            "index": "support_kb",
            "top_k": 5,
            "retrieved_documents": len(documents),
        },
    )
    return documents
```

Хорошие кандидаты:

- название маршрута;
- версия приложения;
- тариф клиента;
- индекс поиска;
- `top_k`;
- название инструмента;
- маршрут планировщика;
- версия промпта;
- режим parser;
- категория ошибки.

Для пользовательского приложения рассмотри дополнительные безопасные измерения: намерение, тональность, вид функции, сигнал обратной связи и необходимость передачи человеку. Если они не очевидны из кода, спроси пользователя перед добавлением.

## Гигиена данных

Не трассируй:

- секреты и ключи API;
- пароли, токены и cookies;
- учётные данные;
- сырые чувствительные пользовательские данные.

Исключение — уже утверждённая в приложении стратегия маскирования. Если аргументы функции шумные или чувствительные, записывай в текущий span или trace только полезные и безопасные поля.

Добавляй минимальный контекст, необходимый для объяснения ошибки, а не всё подряд.

## Отправка в Confident AI

Проверь один из вариантов:

- выполнен `deepeval login`;
- экспортирован `CONFIDENT_API_KEY`.

Для CI и неинтерактивных запусков предпочитай `CONFIDENT_API_KEY`.

После запуска трассы должны появиться в Observatory, где ошибку можно исследовать по компонентам.

## Метрики spans

Прикрепление метрик к spans — это этап оценки, а не инструментирования. Для этого читай `references/traced-evals.md`.

Используй `next_retriever_span`, `next_llm_span`, `next_tool_span` или `next_agent_span` для spans, созданных интеграцией. При ручной инструментировке передавай метрики конкретному `@observe`.

## Проверка

- инструментирован реальный путь выполнения;
- выбрана нативная интеграция, если она доступна;
- spans имеют подходящие типы;
- входы и выходы достаточны для диагностики;
- теги и метаданные не содержат секретов;
- трасса содержит только AI-компоненты;
- spans действительно появляются после запуска;
- состав spans соответствует ожидаемым retriever, tool, llm и agent-этапам.
