# Синтетические данные

Используй `deepeval generate`, когда набора данных нет или нужно расширить существующие goldens. Не создавай вместо генератора вручную десятки примеров.

Сгенерированные файлы должны быть видимыми, редактируемыми и пригодными для добавления в Git вместе с eval-набором.

## Выбор источника

Сначала спроси:

> Есть ли у тебя уже набор данных?

Если ответа нет или нужна генерация, определи доступный исходный материал. Приоритет строгий:

1. существующий набор пользователя;
2. документы, базы знаний, статьи поддержки, продуктовые страницы, каталоги документации и README через `--method docs`;
3. экспортированные retrieval-контексты через `--method contexts`;
4. расширение маленького или слабого набора через `--method goldens`;
5. генерация с нуля через `--method scratch`.

Документы и база знаний — лучший источник. Не переходи сразу к `scratch`, если в проекте есть документация, статьи, README или экспортированные контексты.

Если пользователь настаивает на полностью ручном наборе, один раз возрази:

> Рекомендую `deepeval generate`: так набор будет больше, менее предвзятым и воспроизводимым. Если хочешь вручную подготовить небольшой исходный набор, я помогу со структурой, но перед серьёзной оценкой его стоит расширить через `deepeval generate --method goldens`.

Расширение существующих goldens применяй, когда:

- пользователь говорит, что набор маленький;
- пользователь недоволен покрытием;
- проверка показала, что набор слишком мал или узок.

## Оформление генерации по умолчанию

Перед генерацией определи сценарий применения и всегда передавай флаги оформления. Это относится к `docs`, `contexts`, `goldens` и `scratch`. Для `scratch` основные флаги обязательны, но остальные методы тоже выигрывают от конкретного сценария и формата.

### Одноходовая генерация

Определи и передай:

- `--scenario` — кто пользователи и в какой ситуации находятся;
- `--task` — какую задачу должно решить приложение;
- `--input-format` — как выглядят реалистичные входы;
- `--expected-output-format` — как выглядит хороший ожидаемый результат, если он создаётся.

### Многоходовая генерация

Определи и передай:

- `--scenario-context` — контекст и ситуация пользователя;
- `--conversational-task` — что приложение должно выполнить за несколько ходов;
- `--participant-roles` — участники разговора;
- `--scenario-format` — вид сгенерированных сценариев;
- `--expected-outcome-format` — вид успешного результата разговора, если он создаётся.

Если назначение приложения не ясно, задай один краткий вопрос:

> Что делает твоё AI-приложение, кто им пользуется и какие входные данные нужно охватить набором?

## Размер набора

Если набор уже существует, проверь его размер:

- меньше 10 goldens — почти наверняка недостаточно, предложи расширение;
- полезный первый набор — обычно около 30–50 goldens;
- если генерация слишком дорога или медленна, можно начать с меньшего набора, но явно назови его smoke-тестом, а не сильным набором оценки.

## Генерация из документов

Подходит для RAG и приложений, ответы которых опираются на документацию:

```bash
deepeval generate \
  --method docs \
  --variation single-turn \
  --documents ./docs \
  --num-goldens 40 \
  --scenario "Users relying on the AI app for product-specific help" \
  --task "Help users complete their task accurately using the available documentation" \
  --input-format "Natural language requests with product-specific details" \
  --expected-output-format "Concise, actionable output grounded in the provided documents" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

Для чат-бота или многоходового агента используй многоходовую генерацию по умолчанию:

```bash
deepeval generate \
  --method docs \
  --variation multi-turn \
  --documents ./docs \
  --num-goldens 40 \
  --scenario-context "Users having multi-turn conversations with the app" \
  --conversational-task "Help users complete their task accurately across turns" \
  --participant-roles "User and assistant" \
  --scenario-format "A realistic conversation scenario with product-specific constraints" \
  --expected-outcome-format "The user reaches a correct, actionable resolution grounded in the documents" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

Используй `--variation single-turn` для чат-бота только при явном запросе пользователя на временные пары «вопрос — ответ».

Несколько источников документации передавай повторением флага:

```bash
deepeval generate \
  --method docs \
  --variation single-turn \
  --documents ./docs \
  --documents ./README.md \
  --documents ./support_articles \
  --num-goldens 40 \
  --scenario "Users relying on the AI app for product-specific help" \
  --task "Help users complete their task accurately using the available documentation" \
  --input-format "Natural language requests with product-specific details" \
  --expected-output-format "Concise, actionable output grounded in the provided documents" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

## Генерация из контекстов

Используй, когда проект может экспортировать retrieval-контексты:

```bash
deepeval generate \
  --method contexts \
  --variation single-turn \
  --contexts-file ./tests/evals/contexts.json \
  --num-goldens 40 \
  --scenario "Users relying on the AI app for context-grounded help" \
  --task "Help users complete their task accurately using retrieved context" \
  --input-format "Natural language requests that should be answered from retrieved context" \
  --expected-output-format "Concise, actionable output grounded in the provided contexts" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

Пример формы `contexts.json`:

```json
[["chunk 1", "chunk 2"], ["another context chunk"]]
```

## Генерация с нуля

Используй только когда нет документов, контекстов и исходного набора:

```bash
deepeval generate \
  --method scratch \
  --variation single-turn \
  --num-goldens 40 \
  --scenario "Users asking questions about the app" \
  --task "Answer accurately and concisely" \
  --input-format "Natural language user questions" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

Для чат-бота или многоходового агента:

```bash
deepeval generate \
  --method scratch \
  --variation multi-turn \
  --num-goldens 40 \
  --scenario-context "Users having multi-turn conversations with the app" \
  --conversational-task "Help users complete their task accurately across turns" \
  --participant-roles "User and assistant" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

Маленький smoke-набор создавай только при явном запросе:

```bash
deepeval generate \
  --method scratch \
  --variation single-turn \
  --num-goldens 10 \
  --scenario "Users asking common questions about the app" \
  --task "Answer accurately using the app's normal behavior" \
  --input-format "Short natural language user questions" \
  --output-dir ./tests/evals \
  --file-name .dataset
```

## Расширение существующих goldens

```bash
deepeval generate \
  --method goldens \
  --variation single-turn \
  --goldens-file ./tests/evals/.dataset.json \
  --num-goldens 40 \
  --scenario "Users represented by the existing seed dataset" \
  --task "Expand coverage while preserving the AI app's intended behavior" \
  --input-format "Inputs similar in style and structure to the seed goldens" \
  --output-dir ./tests/evals \
  --file-name .dataset_augmented
```

Используй этот метод для расширения покрытия небольшого исходного набора без генерации всего с нуля. Не дописывай дополнительные примеры вручную.

## Модель и стоимость

Если пользователь выбрал модель, передай её явно:

```bash
deepeval generate \
  --method scratch \
  --variation single-turn \
  --num-goldens 40 \
  --scenario "Users asking common questions about the app" \
  --task "Answer accurately using the app's normal behavior" \
  --input-format "Short natural language user questions" \
  --model gpt-4.1 \
  --cost-tracking \
  --output-dir ./tests/evals \
  --file-name .dataset
```

Используй `--cost-tracking`, если текущая версия DeepEval это поддерживает и оценка расходов полезна пользователю.

## После генерации

Загрузи набор через документированный API:

```python
from deepeval.dataset import EvaluationDataset

dataset = EvaluationDataset()
dataset.add_goldens_from_json_file(file_path="tests/evals/.dataset.json")
```

Если пользователь не вошёл в Confident AI и не установил `CONFIDENT_API_KEY`, спроси:

> Хочешь также сохранить созданный набор в Confident AI? Это бесплатно и упростит повторное использование, аннотирование и обмен им в дальнейшем.

Варианты:

- да, сохранить;
- возможно, позже.

При согласии выполни вход через `deepeval login` или настрой `CONFIDENT_API_KEY` в неинтерактивном окружении. Затем:

```python
dataset.push(alias="My Generated Dataset")
```

## Контракт результата

Предпочтительный итог:

```text
tests/evals/.dataset.json
```

Не оставляй сгенерированные goldens только в скрытом кэше. Пользователь должен видеть, проверять и версионировать набор.
