# Безопасность AI/ML-моделей

## Безопасная загрузка

### PyTorch

Небезопасно:

```python
model = torch.load("model.pt")
```

Безопаснее:

```python
model = torch.load("model.pt", weights_only=True)
```

Загрузка в известную архитектуру:

```python
model = MyModel()
state_dict = torch.load("model.pt", weights_only=True)
model.load_state_dict(state_dict)
```

Проверь поддержку `weights_only` в установленной версии PyTorch. Флаг снижает риск исполнения кода, но не гарантирует безопасность вредоносных тензоров или уязвимостей самого загрузчика.

### SafeTensors

```python
from safetensors.torch import save_file, load_file

save_file(model.state_dict(), "model.safetensors")
state_dict = load_file("model.safetensors")
model.load_state_dict(state_dict)
```

### ONNX

```python
import torch

dummy_input = torch.randn(1, 3, 224, 224)
torch.onnx.export(
    model,
    dummy_input,
    "model.onnx",
    opset_version=17,
    input_names=["input"],
    output_names=["output"],
)
```

Загрузка:

```python
import onnxruntime as ort

session = ort.InferenceSession("model.onnx")
```

### Pandas

Не загружай непроверенный pickle:

```python
df = pd.read_pickle("data.pkl")
```

Предпочитай:

```python
df = pd.read_parquet("data.parquet")
df = pd.read_csv("data.csv")
df = pd.read_feather("data.feather")
```

## Проверка hash

```python
import hashlib


def verify_model(model_path: str, expected_hash: str) -> bool:
    """Проверяет SHA-256 файла модели по заранее полученному значению."""
    sha256 = hashlib.sha256()
    with open(model_path, "rb") as f:
        for chunk in iter(lambda: f.read(8192), b""):
            sha256.update(chunk)
    actual = sha256.hexdigest()
    if actual != expected_hash:
        raise ValueError(
            "Model hash mismatch: "
            f"expected {expected_hash}, got {actual}"
        )
    return True
```

Ожидаемый hash получай из независимого доверенного источника. Hash, скачанный вместе с моделью по той же незащищённой ссылке, не подтверждает происхождение.

## Hugging Face

Плохо — изменяемый `main`:

```python
model = AutoModel.from_pretrained("org/model")
```

Лучше:

```python
from transformers import AutoModel, AutoTokenizer

model = AutoModel.from_pretrained(
    "org/model",
    revision="<полный-commit-hash>",
    trust_remote_code=False,
)
tokenizer = AutoTokenizer.from_pretrained(
    "org/model",
    revision="<полный-commit-hash>",
)
```

Получить текущий commit:

```bash
curl -s https://huggingface.co/api/models/<org>/<model> | jq -r .sha
```

Не копируй revision из примера. `trust_remote_code=True` требует отдельного аудита кода и не должен включаться по умолчанию.

Загрузка отдельного файла:

```python
from huggingface_hub import hf_hub_download

path = hf_hub_download(
    "org/model",
    "model.safetensors",
    revision="<полный-commit-hash>",
)
```

## Сканирование

Picklescan:

```bash
pip install picklescan
picklescan --path model.pkl
picklescan --path ./models/
picklescan --path ./models/ --exit-code
```

ModelScan:

```bash
pip install modelscan
modelscan --path model.h5
modelscan --path ./models/
```

Сканируй до загрузки модели исполняющей средой. Отрицательный результат сканера не делает файл доверенным.

## `.gitignore`

```gitignore
*.pkl
*.pickle
*.pt
*.pth
*.h5
*.hdf5
*.joblib
*.ckpt
*.bin

.cache/huggingface/
.cache/torch/
```

Не запрещай автоматически `.safetensors` и `.onnx`, но большие файлы всё равно лучше хранить в LFS или реестре.

## Git LFS

```bash
git lfs install
git lfs track "*.safetensors"
git lfs track "*.onnx"
git lfs track "*.pt"
```

Проверь `.gitattributes`:

```text
*.safetensors filter=lfs diff=lfs merge=lfs -text
*.onnx filter=lfs diff=lfs merge=lfs -text
*.pt filter=lfs diff=lfs merge=lfs -text
```

LFS не сканирует содержимое и не заменяет подпись или проверку происхождения.

## CI

```yaml
name: Model Security Scan

on:
  pull_request:
    paths:
      - "models/**"
      - "*.py"

jobs:
  scan-models:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<полный-SHA>

      - name: Install scanners
        run: pip install picklescan modelscan

      - name: Scan model files
        run:
          find . -type f \\( -name "*.pkl" -o -name "*.pt" \\
            -o -name "*.pth" -o -name "*.h5" \\) -print0 |
          while IFS= read -r -d '' f; do
            picklescan --path "$f" --exit-code
            modelscan --path "$f"
          done

      - name: Check unsafe load calls
        run:
          if grep -rn 'torch\.load(' --include='*.py' |
            grep -v 'weights_only=True'; then
            echo "::error::Found torch.load() without weights_only=True"
            exit 1
          fi
```

Такой grep — только базовая проверка. Он может дать ложные срабатывания на комментарии или обёртки, поэтому результат просматривай вручную.

## Изоляция загрузки

Для рискованной legacy-загрузки используй отдельный процесс с тайм-аутом:

```python
import subprocess
import sys


def load_model_sandboxed(model_path: str) -> str:
    """Загружает модель в отдельном процессе с минимальным окружением."""
    result = subprocess.run(
        [
            sys.executable,
            "-c",
            (
                "import torch; "
                f"model = torch.load({model_path!r}, weights_only=True); "
                "print('loaded')"
            ),
        ],
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(result.stderr)
    return result.stdout
```

Отдельный процесс сам по себе не является песочницей. Для сильной изоляции используй контейнер без сети, секретов и лишних томов:

```bash
docker run --rm --network=none \
  --read-only \
  -v ./model.pt:/model.pt:ro \
  <проверенный-образ-с-python-и-torch>@sha256:<digest> \
  python -c "import torch; torch.load('/model.pt', weights_only=True); print('OK')"
```

Не используй непроверенный базовый образ и не монтируй домашний каталог.

## Проверка

- происхождение модели и revision зафиксированы;
- безопасный формат предпочтительнее pickle;
- hash получен независимо;
- `trust_remote_code` отключён без аудита;
- модель сканируется до загрузки;
- рискованная загрузка изолирована;
- CI проверяет опасные вызовы;
- модель не попадает в Git без необходимости.
