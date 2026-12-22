# Pytest-наборы для сквозной оценки

Используй этот формат как основной для CI/CD. Каждый тест запускает один golden через реальную точку входа приложения.

Если доступна трассировка или нативная интеграция, передавай golden непосредственно в DeepEval:

```python
assert_test(golden=golden, metrics=...)
```

Шаблоны:

- `templates/test_single_turn_tracing.py` — основной одноходовый сценарий;
- `templates/test_single_turn_no_tracing.py` — только после явного отказа от трассировки или если трассировка технически невозможна;
- `templates/test_multi_turn_e2e.py` — чат-боты и многоходовые агенты.

## Основная форма

Если есть интеграция, используй её callback или настройку инструментирования. Если нативной интеграции нет, оберни точку входа через `@observe` и обнови выход трассировки.

```python
from importlib import import_module

import pytest

from deepeval import assert_test
from deepeval.dataset import EvaluationDataset, Golden

from metrics import SINGLE_TURN_TRACE_METRICS

ai_app = import_module("ai_app")


dataset = EvaluationDataset()
dataset.add_goldens_from_json_file(file_path="tests/evals/.dataset.json")


@pytest.mark.parametrize("golden", dataset.goldens)
def test_llm_app(golden: Golden):
    ai_app.run_traced_ai_app(golden.input)
    assert_test(golden=golden, metrics=SINGLE_TURN_TRACE_METRICS)
```

Запускай через:

```bash
deepeval test run tests/evals/test_<app>.py
```

Не используй чистый `pytest` как основную команду. Для диагностики импорта и синтаксиса он допустим, но итоговая оценка должна проходить через DeepEval.

## Правило «интеграция сначала»

Перед ручной инструментировкой определи, есть ли нативная интеграция для фреймворка, SDK или провайдера. Читай соответствующую документацию точной версии проекта, если она доступна.

Нативная интеграция должна быть первым вариантом. Ручной `@observe` оставляй для неподдерживаемых компонентов или внешних границ приложения. Подробности — в `references/tracing.md`.

Для интеграции форма остаётся той же:

```python
@pytest.mark.parametrize("golden", dataset.goldens)
def test_agent(golden: Golden):
    run_ai_app_with_integration_tracing(golden.input)
    assert_test(golden=golden, metrics=SINGLE_TURN_TRACE_METRICS)
```

Не превращай трассируемый запуск в ручной `LLMTestCase`.

## Метрики spans в том же файле

Метрики компонентов являются частью одноходовой трассируемой оценки. Не создавай для них отдельный тестовый файл.

Прикрепляй span-метрики на границе компонента, а `assert_test(golden=golden, ...)` оставляй на уровне всей трассировки.

Если интеграция создаёт span компонента, используй `next_*_span(metrics=[...])`:

```python
from deepeval.tracing import next_retriever_span

from metrics import RETRIEVER_SPAN_METRICS


@pytest.mark.parametrize("golden", dataset.goldens)
def test_agent(golden: Golden):
    with next_retriever_span(metrics=RETRIEVER_SPAN_METRICS):
        run_ai_app_with_integration_tracing(golden.input)
    assert_test(golden=golden, metrics=SINGLE_TURN_TRACE_METRICS)
```

Если компонент инструментируется вручную или интеграция поддерживает наблюдаемые компоненты, используй:

```python
@observe(metrics=GENERATOR_LLM_SPAN_METRICS)
def call_model(messages):
    ...
```

## Запасной путь без трассировки

Используй шаблон без трассировки только когда трассировка осознанно исключена. В этом случае допустима небольшая обёртка вокруг вызова приложения, поскольку шаблон:

1. получает фактический вывод;
2. строит минимальный `LLMTestCase` из вывода и ссылочных полей golden;
3. вызывает `assert_test(test_case=..., metrics=...)`.

Не используй этот путь для обхода ошибок трассировки без объяснения пользователю: при потере трассировок диагностика может скрыть настоящую причину сбоя.

## Полезные флаги `deepeval test run`

Если сомневаешься в доступных флагах:

```bash
deepeval test run --help
```

| Флаг | Когда применять |
| --- | --- |
| `--identifier`, `-id` | Пометить запуск понятным контекстом, например `iterating-on-retrieval-round-1` или `iterating-on-tool-use-round-2`. |
| `--num-processes`, `-n` | Ускорить большой набор через pytest-xdist. Начни примерно с `-n 5` на обычной машине и `-n 10` на более мощной. |
| `--ignore-errors`, `-i` | Продолжить запуск при отдельных ошибках оценки DeepEval. Полезно для больших наборов. |
| `--skip-on-missing-params`, `-s` | Пропускать случаи, где нет полей, нужных метрике, вместо падения всего запуска. |
| `--display`, `-d` | Управлять уровнем подробности вывода, если его слишком много. |

Хорошая отправная команда для нетривиального набора:

```bash
deepeval test run tests/evals/test_<app>.py \
  --identifier "iterating-on-<purpose>-round-1" \
  --num-processes 5 \
  --ignore-errors \
  --skip-on-missing-params
```

Используй идентификаторы по назначению раунда и держи их в kebab-case: их проще читать локально и в отчётах Confident AI.

Увеличивай `--num-processes` только если машина и лимиты провайдера модели выдерживают большую конкурентность.

## Многоходовые сквозные проверки

Для чат-бота или многоходового агента используй `templates/test_multi_turn_e2e.py`:

1. загрузи conversational goldens;
2. создай `ConversationSimulator` с callback реального приложения;
3. смоделируй разговорные тестовые случаи;
4. параметризуй тест уже по смоделированным случаям.

Минимальная форма:

```python
from importlib import import_module

import pytest

from deepeval import assert_test
from deepeval.dataset import EvaluationDataset
from deepeval.simulator import ConversationSimulator

from metrics import MULTI_TURN_METRICS

MAX_TURNS = 10
ai_app = import_module("ai_app")

simulator = ConversationSimulator(model_callback=ai_app.chatbot_callback)
dataset = EvaluationDataset()
dataset.add_goldens_from_json_file(file_path="tests/evals/.dataset.json")


@pytest.mark.parametrize(
    "test_case",
    simulator.simulate(
        conversational_goldens=dataset.goldens,
        max_user_simulations=MAX_TURNS,
    ),
)
def test_conversation(test_case):
    assert_test(test_case=test_case, metrics=MULTI_TURN_METRICS)
```

Многоходовые evals должны использовать разговорные метрики:

- `ConversationCompletenessMetric`;
- `RoleAdherenceMetric`;
- `TurnRelevancyMetric`;
- `ConversationalGEval`.

Не используй для них одноходовые метрики `LLMTestCase`.

## Python-скрипт как исключение

Создавай отдельный Python-скрипт только если пользователь настаивает против pytest. Объясни, что pytest предпочтителен: он оставляет долговременный набор для повторных локальных запусков и CI.

Для трассируемого одноходового скрипта используй `evals_iterator` с goldens:

```python
for golden in dataset.evals_iterator(metrics=SINGLE_TURN_TRACE_METRICS):
    run_ai_app_with_integration_tracing(golden.input)
```

Используй `evaluate()` только когда он действительно лучше подходит для уже построенного списка тестовых случаев.
