# Трассируемые evals

Трассировка — основной путь одноходовой оценки, когда приложение может создавать трассы через интеграцию DeepEval или ручную инструментировку.

Трасса — это сквозное выполнение, spans — компоненты приложения. Метрики компонентов прикрепляются к конкретным spans в той же одноходовой трассируемой проверке, а не выносятся в отдельную форму тестов.

Этот справочник описывает сторону трассировки, связанную с оценкой: прикрепление метрик к spans и формы pytest/script. Инструментирование приложения, выбор интеграции, типы spans и метаданные описаны в `references/tracing.md`.

## Метрики компонентов

Если метрика относится к конкретному компоненту, оставь её в одноходовой трассируемой проверке и закрепи за точным span.

Если span создаёт поддерживаемая интеграция, подготовь метрики для следующего span нужного типа:

```python
from deepeval.tracing import next_retriever_span

from metrics import RETRIEVER_SPAN_METRICS


with next_retriever_span(metrics=RETRIEVER_SPAN_METRICS):
    run_ai_app_with_integration_tracing(golden.input)
```

Если используется ручная инструментировка или интеграция поддерживает наблюдаемые spans, прикрепи метрики прямо к `@observe`:

```python
from deepeval.tracing import observe

from metrics import GENERATOR_LLM_SPAN_METRICS


@observe(type="llm", metrics=GENERATOR_LLM_SPAN_METRICS)
def call_model(messages):
    ...
```

Называй списки по компоненту:

- `RETRIEVER_SPAN_METRICS`;
- `GENERATOR_LLM_SPAN_METRICS`;
- `ORDER_LOOKUP_TOOL_SPAN_METRICS`.

Не создавай один общий `COMPONENT_METRICS` для всего приложения.

Используй функцию, соответствующую типу span, который создаёт интеграция:

- `next_agent_span`;
- `next_llm_span`;
- `next_tool_span`;
- `next_retriever_span`.

## Pytest и script

Для CI/CD предпочтителен pytest-шаблон из `references/pytest-e2e-evals.md`. Передай `Golden` через трассируемое приложение и проверь трассу:

```python
@pytest.mark.parametrize("golden", dataset.goldens)
def test_agent(golden: Golden):
    run_ai_app_with_integration_tracing(golden.input)
    assert_test(golden=golden, metrics=TRACE_METRICS)
```

Для скриптов или отдельных итерационных циклов используй `evals_iterator`:

```python
for golden in dataset.evals_iterator(metrics=TRACE_METRICS):
    run_ai_app_with_integration_tracing(golden.input)
```

Не преобразуй трассируемую одноходовую проверку в рукотворный `LLMTestCase`, если пользователь явно не выбрал режим без трассировки.

## Confident AI

Если пользователь выбрал результаты Confident AI, проверь одно из двух:

- выполнен `deepeval login`;
- экспортирован `CONFIDENT_API_KEY`.

Для CI и других неинтерактивных запусков предпочитай `CONFIDENT_API_KEY`. После оценки открой последний размещённый отчёт, если это уместно:

```bash
deepeval view
```

## Когда spans не появляются

Проверь по порядку:

1. трассировка действительно включена в текущем пути выполнения;
2. интеграция установлена и настроена для используемой версии;
3. вызывается та же функция приложения, которая инструментирована;
4. ручной `@observe` стоит на пути выполнения, а не на обходной ветке;
5. типы spans совпадают с метриками;
6. чувствительные поля отфильтрованы, а не вся трасса отключена;
7. сетевые и учётные настройки позволяют отправить результаты.

Не считай отсутствие spans успехом только потому, что pytest-запуск прошёл.
