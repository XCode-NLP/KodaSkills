# Секреты, учётные данные и подпись

## Сканирование

Проверь установленный инструмент и его актуальную документацию. Пример с Betterleaks:

```bash
betterleaks --path .
betterleaks --path . --scan-history
betterleaks --path . --staged-only
```

Пример `.betterleaks.toml`:

```toml
[allowlist]
paths = [
  "test/fixtures/",
  "**/*_test.go",
  "**/*.test.ts",
  "docs/examples/",
]

regexes = [
  "EXAMPLE_KEY",
  "your-api-key-here",
  "changeme",
]
```

Allowlist используй только для заведомо фиктивных значений. Регулярное выражение `password123` может скрыть реальный слабый секрет, поэтому не добавляй его по умолчанию.

В отчёте маскируй находку. Не копируй токены в чат, логи, скриншоты или issue.

## Pre-commit

Дополнительный слой через pre-commit:

```yaml
repos:
  - repo: https://github.com/betterleaks/betterleaks
    rev: <проверенный-тег-или-SHA>
    hooks:
      - id: betterleaks
```

```bash
pip install pre-commit
pre-commit install
pre-commit run betterleaks --all-files
```

Hook можно обойти, поэтому серверная проверка и push protection обязательны для критичных репозиториев.

## `.gitignore`

```gitignore
.env
.env.*
!.env.example
!.env.test

*.pem
*.key
*.p12
*.pfx
*.jks
*.keystore

.npmrc
.pypirc
.docker/config.json

.aws/credentials
.azure/
.config/gcloud/

terraform.tfvars
*.auto.tfvars
.terraform/
```

Не добавляй в исключения `.env.test`, если там есть настоящие секреты. `.gitignore` не защищает уже отслеживаемые файлы: их нужно убрать из индекса отдельным изменением.

## `.env.example`

```bash
DATABASE_URL=postgresql://user:password@localhost:5432/dbname
API_KEY=your-api-key-here
SECRET_KEY=generate-a-random-secret
AWS_REGION=us-east-1
STRIPE_SECRET_KEY=sk_test_example
SENDGRID_API_KEY=SG.example
```

Даже пример не должен содержать рабочий ключ. Локальные пароли тоже делай явно фиктивными.

## GitHub secret scanning

В настройках репозитория включи:

1. Secret scanning.
2. Push protection.
3. Validity checks, если доступны и допустимы политикой.

Для организации применяй централизованную конфигурацию после пилота, чтобы не заблокировать команды неожиданными ложными срабатываниями.

## PAT и сервисные учётные записи

- используй fine-grained PAT вместо classic;
- ограничивай конкретными репозиториями;
- устанавливай срок, рекомендованный политикой, обычно не более 90 дней;
- давай read-only, если запись не нужна;
- для автоматизации предпочитай GitHub App;
- в workflows предпочитай `GITHUB_TOKEN`;
- не передавай токен через командную строку, если инструмент поддерживает безопасное хранилище или stdin;
- регулярно пересматривай приложения и токены.

Аудит fine-grained PAT организации:

```bash
gh api /orgs/<org>/personal-access-tokens --paginate
```

Для этой команды нужны соответствующие права администратора.

## Утечка в Git

Порядок:

1. Немедленно отзови и перевыпусти скомпрометированный секрет.
2. Проверь журналы использования.
3. Проверь доступные секрету ресурсы и соседние учётные данные.
4. Только затем планируй очистку истории.

Удаление строки из последнего коммита не делает секрет безопасным: он остаётся в истории, форках, кэшах и у тех, кто уже его получил.

Для очистки можно использовать `git-filter-repo` или BFG. Это изменяет историю, поэтому требуется отдельное подтверждение и координация.

После переписывания:

- force-push ветки и теги только по заранее согласованному плану;
- участники переклонируют репозиторий;
- при необходимости обратись в поддержку GitHub для очистки кэшей;
- проверь защищённые ссылки, форки и CI-кэши;
- повтори ротацию, если есть сомнения.

Не выполняй эти действия автоматически во время обычного аудита.

## Подпись SSH

Git 2.34+:

```bash
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519.pub
git config --global commit.gpgsign true
git config --global tag.gpgsign true
```

Для локальной проверки добавь публичный ключ в allowed signers:

```bash
printf '%s %s\n' "your_email@example.com" "$(cat ~/.ssh/id_ed25519.pub)" \
  >> ~/.config/git/allowed_signers
git config --global gpg.ssh.allowedSignersFile ~/.config/git/allowed_signers
```

## Подпись GPG

```bash
gpg --full-generate-key
gpg --list-secret-keys --keyid-format=long

git config --global user.signingkey <key-id>
git config --global commit.gpgsign true
git config --global tag.gpgsign true

gpg --armor --export <key-id>
```

Приватный ключ не публикуй и не передавай. Экспортируется только публичная часть.

## Gitsign

```bash
git config gpg.x509.program gitsign
git config gpg.format x509
git config commit.gpgsign true
git config tag.gpgsign true
```

Проверь OIDC-идентичность и политику хранения прозрачного журнала. Keyless-подпись убирает управление ключами, но добавляет зависимость от инфраструктуры Sigstore.

## Ротация

При утечке считай, что возможен lateral movement:

1. сам утёкший секрет;
2. ресурсы, к которым он давал доступ;
3. соседние секреты того же окружения;
4. производные ключи нижестоящих систем.

Примеры:

```bash
aws iam create-access-key --user-name <user>
aws iam delete-access-key --user-name <user> --access-key-id <old-key-id>
```

AWS, npm, GitHub и облачные операции выполняй только после подтверждения. Для GitHub PAT ротация обычно выполняется через веб-интерфейс.

## Проверка

- секреты замаскированы в отчёте;
- история проверена;
- `.env.example` не содержит рабочих значений;
- push protection включён, если доступен;
- при утечке ротация предшествует косметической очистке;
- force-push и переписывание истории согласованы отдельно;
- подпись включена там, где важна проверка авторства;
- приватные ключи не попали в репозиторий и чат.
