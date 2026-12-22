# Усиление IaC

## Версии модулей и провайдеров

Плохо — плавающая версия:

```hcl
module "vpc" {
  source = "terraform-aws-modules/vpc/aws"
}
```

Лучше:

```hcl
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.16.0"
}

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "5.82.2"
    }
  }
}
```

Версии из примера не являются рекомендацией. Выбери актуальные совместимые версии, проверь changelog и план изменений.

## Lockfile

Создай hash для целевых платформ:

```bash
terraform providers lock \
  -platform=linux_amd64 \
  -platform=darwin_amd64 \
  -platform=darwin_arm64
```

Коммить `.terraform.lock.hcl`. Для OpenTofu используй соответствующую команду `tofu providers lock` и проверь доступные платформы. Не обновляй lockfile автоматически без просмотра диффа.

## Checkov

```bash
pip install checkov
checkov -d .
checkov -d . --framework terraform
checkov -d . -o sarif > checkov-results.sarif
```

Пропуски проверок оформляй точечно с причиной:

```bash
checkov -d . --skip-check CKV_AWS_18
```

Не превращай мягкий режим в постоянный обход всех правил. Зафиксируй владельца и срок пересмотра исключения.

## tflint

```bash
tflint --init
tflint --recursive
```

`.tflint.hcl`:

```hcl
plugin "aws" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}

rule "terraform_required_version" {
  enabled = true
}

rule "terraform_required_providers" {
  enabled = true
}

rule "terraform_naming_convention" {
  enabled = true
  format  = "snake_case"
}
```

Версии плагинов проверяй и обновляй через обычный процесс ревью.

## Provisioner

Опасный шаблон:

```hcl
resource "null_resource" "setup" {
  provisioner "local-exec" {
    command = "curl -s https://example.com/script.sh | bash"
  }
}
```

`local-exec` и `external` запускают код вне декларативной модели Terraform. Сначала рассмотри встроенные ресурсы, cloud-init с проверенным образом, immutable image или отдельный управляемый этап конфигурации.

Пример OPA/Rego-запрета:

```rego
package terraform.provisioners

deny[msg] {
  resource := input.resource_changes[_]
  provisioner := resource.change.after.provisioner[_]
  provisioner.type == "local-exec"
  msg := sprintf("local-exec provisioner not allowed in %s", [resource.address])
}

deny[msg] {
  resource := input.resource_changes[_]
  provisioner := resource.change.after.provisioner[_]
  provisioner.type == "external"
  msg := sprintf("external provisioner not allowed in %s", [resource.address])
}
```

Проверяй политики на реальном плане: часть provisioner может появиться из модулей, а не из корневого файла.

## State

Пример удалённого state:

```hcl
terraform {
  backend "s3" {
    bucket         = "<bucket>"
    key            = "prod/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    kms_key_id     = "<kms-key-arn>"
    dynamodb_table = "<lock-table>"
  }
}
```

Требования:

- шифрование на стороне хранилища;
- версионирование;
- доступ только CI и ограниченным администраторам;
- блокировка state;
- запрет коммита state;
- журналирование чтения и изменения;
- защищённый резервный путь восстановления.

State часто содержит секреты даже при шифровании. Не выводи его целиком в логи и отчёты.

## Drift

```bash
terraform init
terraform plan -detailed-exitcode
```

Коды возврата:

- `0` — изменений нет;
- `1` — ошибка;
- `2` — обнаружены изменения.

В CI обрабатывай эти коды отдельно. Не применяй план автоматически, если drift появился вне обычного PR-процесса: сначала выясни источник.

## Подписанные коммиты

Для критичного репозитория включи требование подписи через ruleset. Локальная настройка:

```bash
git config --global commit.gpgsign true
git config --global user.signingkey <key-id>
```

Подпись не заменяет ревью, но помогает связать изменение с доверенной идентичностью.

## Проверка

- модули и провайдеры закреплены;
- lockfile коммитится и содержит целевые платформы;
- сканеры запускаются на каждом PR;
- исключения обоснованы;
- provisioner запрещены или явно одобрены;
- state зашифрован, версионируется и недоступен лишним ролям;
- drift разбирается, а не применяется вслепую;
- план проверяется до apply.
