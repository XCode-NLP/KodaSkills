# Наборы данных

Используй документированные API `EvaluationDataset` непосредственно. Не создавай в шаблонах собственные обёртки загрузки без необходимости.

Порядок выбора источника строгий:

1. спроси, есть ли у пользователя набор;
2. если есть, загрузи его документированным API `EvaluationDataset`;
3. если нет, прочитай `synthetic-data.md` и создай набор через `deepeval generate`.

Не выдумывай goldens вручную. Для первого полезного набора ориентируйся примерно на 30–50 примеров.

Если пользователь настаивает на ручном наборе, предупреди, что сгенерированный набор обычно менее предвзят и лучше воспроизводится. Затем предложи расширить ручной исходный набор через:

```bash
deepeval generate --method goldens
```

## Проверка размера

Если набор уже существует, проверь его размер до принятия в работу:

- меньше 10 goldens — вероятно, слишком мало;
- около 30–50 — хороший размер первого сгенерированного набора;
- если набор маленький или пользователь недоволен покрытием, прочитай `synthetic-data.md` и расширь его через генератор.

## Локальный JSON

```python
from deepeval.dataset import EvaluationDataset

dataset = EvaluationDataset()
dataset.add_goldens_from_json_file(file_path="tests/evals/.dataset.json")
```

## Локальный JSONL

```python
dataset = EvaluationDataset()
dataset.add_goldens_from_jsonl_file(file_path="tests/evals/.dataset.jsonl")
```

## Локальный CSV

```python
dataset = EvaluationDataset()
dataset.add_goldens_from_csv_file(file_path="tests/evals/.dataset.csv")
```

Если в CSV используются нестандартные названия колонок, укажи документированные аргументы колонок при адаптации шаблона.

## Набор из Confident AI

```python
dataset = EvaluationDataset()
dataset.pull(alias="My Evals Dataset")
```

Используй этот вариант, когда пользователь сообщил, что набор находится в Confident AI, и доступны учётные данные либо доступ через MCP/API.

## Соглашение pytest

Загружай набор прямо в тестовом файле непосредственно перед параметризацией:

```python
dataset = EvaluationDataset()
dataset.add_goldens_from_json_file(file_path="tests/evals/.dataset.json")


@pytest.mark.parametrize("golden", dataset.goldens)
def test_llm_app(golden):
    ...
```

Если сквозные тестовые случаи необходимо построить до проверки, добавь их через:

```python
dataset.add_test_case(test_case)
```

Затем параметризуй тест через `dataset.test_cases`, если это лучше соответствует приложению.

## Одноходовые и многоходовые наборы

Загруженный набор должен быть либо одноходовым, либо многоходовым. Не смешивай `Golden` и `ConversationalGolden` в одном наборе.

Для чат-бота или многоходового агента набор содержит `ConversationalGolden`. После загрузки передай `dataset.goldens` в:

```python
ConversationSimulator.simulate(...)
```

Полученные `ConversationalTestCase` используй для параметризации pytest.

## Проверка перед запуском

- путь к файлу существует и читается;
- формат соответствует содержимому;
- размер набора оценён;
- обязательные поля соответствуют метрикам;
- многоходовые и одноходовые элементы не смешаны;
- данные не содержат секретов и лишних персональных сведений;
- исключения и синтетические допущения описаны в итоговом отчёте.
