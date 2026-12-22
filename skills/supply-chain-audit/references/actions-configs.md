# Усиление GitHub Actions

## Закрепление actions

Плохо — тег может быть перемещён:

```yaml
- uses: actions/checkout@v4
```

Лучше — полный SHA коммита и комментарий с версией:

```yaml
- uses: actions/checkout@b4ffde65f46336ab88eb53be808477a3936bae11 # v4.1.1
```

Для аннотированного тега получи SHA коммита:

```bash
git ls-remote https://github.com/actions/checkout.git "refs/tags/v4.1.1^{}"
```

Если вывод пуст, это lightweight tag:

```bash
git ls-remote https://github.com/actions/checkout.git refs/tags/v4.1.1
```

Не используй SHA объекта аннотированного тега вместо коммита. Не копируй SHA из примера: получи его заново и проверь репозиторий.

Автоматизация:

```bash
npx pin-github-action .github/workflows/*.yml
```

Перед запуском проверь происхождение инструмента. После массового pinning обязателен дифф и тестирование.

## Обновления pinned actions

`.github/dependabot.yml`:

```yaml
version: 2
updates:
  - package-ecosystem: "github-actions"
    directory: "/"
    schedule:
      interval: "weekly"
```

Автоматические PR на обновление SHA тоже требуют ревью: неизменяемость SHA не гарантирует безопасность нового кода.

## Минимальные permissions

```yaml
permissions:
  contents: read

jobs:
  build:
    runs-on: ubuntu-latest
    permissions:
      contents: read
      packages: write
    steps:
      - uses: actions/checkout@<полный-SHA>
```

Ориентиры:

| Задача | Минимальные права |
| --- | --- |
| checkout | `contents: read` |
| push | `contents: write` |
| создать PR | `contents: write`, `pull-requests: write` |
| опубликовать пакет | `packages: write` |
| OIDC-деплой | `id-token: write` |
| комментировать issue | `issues: write` |
| читать участников организации | `members: read` |

Права указывай на самом узком уровне. Не копируй `write-all`.

## `pull_request_target`

Опасный шаблон: workflow из базовой ветки получает секреты, но выполняет код PR.

```yaml
on:
  pull_request_target:
    types: [opened, synchronize]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<полный-SHA>
        with:
          ref: ${{ github.event.pull_request.head.sha }}
      # Код атакующего может получить секреты.
```

Предпочтительный безопасный вариант:

```yaml
on:
  pull_request:
    types: [opened, synchronize]
```

Если `pull_request_target` необходим, не выполняй код PR. Обрабатывай только метаданные и при необходимости явно ограничь запуск доверенной меткой:

```yaml
on:
  pull_request_target:
    types: [labeled]

jobs:
  build:
    if: contains(github.event.pull_request.labels.*.name, 'safe-to-test')
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<полный-SHA>
      # Только базовый код; PR обрабатывается как данные.
```

Проверь, кто может ставить метку и что происходит при последующих коммитах.

## Инъекции через выражения

Не вставляй недоверенные поля напрямую в shell:

```yaml
- run: echo "${{ github.event.issue.title }}"
```

Передай данные через переменную окружения и используй безопасные кавычки shell:

```yaml
- env:
    ISSUE_TITLE: ${{ github.event.issue.title }}
  run: printf '%s\n' "$ISSUE_TITLE"
```

Особое внимание: заголовки PR и issue, имена веток, тело комментария, сообщения коммитов. Не полагайся только на экранирование — исключай выполнение данных как кода.

## Zizmor

```bash
pip install zizmor
zizmor .github/workflows/
```

Проверяй:

- `pull_request_target` с checkout PR;
- незакреплённые actions;
- широкие permissions;
- script injection;
- небезопасные устаревшие команды.

## Tag rulesets

В настройках репозитория создай ruleset для тегов:

1. цель — Tag;
2. шаблон — релизные теги, например `v*`;
3. запрети force-push;
4. запрети удаление;
5. оставь обход только релизной автоматизации;
6. по возможности примени на уровне организации.

## OIDC

```yaml
permissions:
  id-token: write
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@<полный-SHA>
        with:
          role-to-assume: arn:aws:iam::<account>:role/github-deploy
          aws-region: us-east-1
```

Настрой trust policy на конкретные репозиторий, ветку, environment и audience. Не ограничивайся заменой ключей на OIDC, если роль остаётся слишком широкой.

## CODEOWNERS

```text
.github/workflows/ @yourorg/security-team
.github/actions/ @yourorg/security-team
.github/dependabot.yml @yourorg/security-team
```

## PAT и сервисные учётные записи

- предпочитай `GITHUB_TOKEN`;
- для автоматизации рассмотри GitHub App;
- fine-grained PAT ограничь конкретными репозиториями и сроком;
- права — минимальные, по умолчанию read-only;
- не храни токены в workflow, скриптах или артефактах;
- регулярно пересматривай токены и установки приложений.

## Runtime-контроль runner

Harden Runner:

```yaml
steps:
  - name: Harden Runner
    uses: step-security/harden-runner@<полный-SHA>
    with:
      egress-policy: audit
```

Начни с аудита, собери baseline, затем переводи в block. Блокировка без наблюдения может сломать зависимости сборки. Для self-hosted runner дополнительно отслеживай чтение секретов, `/proc/<pid>/mem`, неожиданные процессы и сетевые соединения.

## Проверка

- каждый внешний action закреплён по SHA коммита;
- permissions минимальны;
- недоверенный код PR не выполняется в привилегированном контексте;
- теги и ветки защищены;
- OIDC ограничен доверенными claims;
- обновления actions проходят ревью;
- runtime-мониторинг не создаёт ложного ощущения полной защиты.
