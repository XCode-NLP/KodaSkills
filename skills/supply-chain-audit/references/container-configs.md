# Конфигурация контейнеров

## Dockerfile: базовый образ

Плохо — тег может быть перемещён:

```dockerfile
FROM node:18-alpine
```

Лучше — тег и реальный digest:

```dockerfile
FROM node:18-alpine@sha256:<реальный-digest>
```

Digest получай из registry:

```bash
docker buildx imagetools inspect node:18-alpine \
  --format '{{json .Manifest}}' | jq -r '.digest'
```

Для многоплатформенной сборки важен digest манифеста. Не подставляй значение из примера.

## Non-root

```dockerfile
FROM node:18-alpine@sha256:<реальный-digest>

WORKDIR /app

RUN addgroup -S appgroup && adduser -S appuser -G appgroup

COPY package.json pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile --ignore-scripts

COPY . .

USER appuser

EXPOSE 3000
CMD ["node", "server.js"]
```

Проверь права на рабочие каталоги и тома. Если приложению нужно писать в каталог, дай права точечно, а не возвращай root.

## Многоступенчатая сборка

```dockerfile
FROM node:18-alpine@sha256:<реальный-digest> AS builder
WORKDIR /app
COPY package.json pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile --ignore-scripts
COPY . .
RUN pnpm build

FROM gcr.io/distroless/nodejs18-debian12@sha256:<реальный-digest>
WORKDIR /app
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/node_modules ./node_modules
CMD ["dist/server.js"]
```

Проверь совместимость архитектуры, glibc/musl, сертификатов, часовых поясов и native-зависимостей. Минимальный образ не должен ломать наблюдаемость и аварийное обслуживание без компенсирующих мер.

## Hadolint

```bash
hadolint Dockerfile
```

Важные правила:

- `DL3006` — у `FROM` нет тега;
- `DL3007` — используется `latest`;
- `DL3002` — последний пользователь root;
- `DL3008` — не закреплены версии `apt-get`;
- `DL3018` — не закреплены версии `apk add`.

Версии системных пакетов закрепляй с учётом репозитория и срока жизни базового образа. Одно лишь выполнение правила не гарантирует воспроизводимость, если репозиторий изменился.

## Сканирование

Grype:

```bash
grype <image>:<tag>
grype <image>:<tag> --fail-on high
grype <image>:<tag> -o sarif > grype-results.sarif
```

Trivy:

```bash
trivy image <image>:<tag>
trivy image --severity CRITICAL --exit-code 1 <image>:<tag>
trivy image --format cyclonedx --output sbom.json <image>:<tag>
```

Порог `high` и `CRITICAL` выбирай по политике. Не скрывай низкие находки, если они массово повторяются или достижимы из приложения.

Пример CI:

```yaml
jobs:
  scan:
    runs-on: ubuntu-latest
    steps:
      - name: Build image
        run: docker build -t myapp:${{ github.sha }} .
      - name: Scan with Grype
        run: grype myapp:${{ github.sha }} --fail-on high
      - name: Lint Dockerfile
        run: hadolint Dockerfile
```

## Cosign

Ключевая подпись через OIDC:

```bash
cosign sign --yes <registry>/<org>/<image>@sha256:<digest>
```

Проверка:

```bash
cosign verify <registry>/<org>/<image>@sha256:<digest> \
  --certificate-identity=<ожидаемая-идентичность> \
  --certificate-oidc-issuer=<ожидаемый-издатель>
```

Прикрепи SBOM:

```bash
cosign attach sbom --sbom sbom.json \
  <registry>/<org>/<image>@sha256:<digest>
```

Проверяй подпись именно того digest, который развёртывается. Подпись тега без неизменяемого digest оставляет окно подмены.

## Kyverno

Требование подписи:

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: require-signed-images
spec:
  validationFailureAction: Enforce
  rules:
    - name: verify-signature
      match:
        any:
          - resources:
              kinds:
                - Pod
      verifyImages:
        - imageReferences:
            - "ghcr.io/<org>/*"
          attestors:
            - entries:
                - keyless:
                    subject: "<ожидаемая-идентичность>"
                    issuer: "<ожидаемый-издатель>"
```

Требование non-root:

```yaml
apiVersion: kyverno.io/v1
kind: ClusterPolicy
metadata:
  name: require-non-root
spec:
  validationFailureAction: Enforce
  rules:
    - name: non-root-containers
      match:
        any:
          - resources:
              kinds:
                - Pod
      validate:
        message: "Containers must not run as root"
        pattern:
          spec:
            containers:
              - securityContext:
                  runAsNonRoot: true
```

Сначала проверь политики в audit-режиме, иначе можно заблокировать системные и сторонние рабочие нагрузки.

## Базовые образы

| Образ | Размер | Shell | Менеджер пакетов | libc | Когда подходит |
| --- | --- | --- | --- | --- | --- |
| Alpine | около 5 МБ | ash | apk | musl | привычная минимальная среда |
| Distroless | около 2–20 МБ | нет | нет | glibc | production без shell-отладки |
| Wolfi | около 5–15 МБ | опционально | apk | glibc | совместимость и безопасность |
| Scratch | 0 МБ | нет | нет | нет | статические Go/Rust-бинарники |

Для distroless заранее определи, как будут выполняться диагностика, healthcheck и аварийное расследование.

## Проверка

- digest реальный и соответствует целевой архитектуре;
- контейнер запускается non-root;
- сборка воспроизводится без сети, если заявлена герметичность;
- сканер и Hadolint проходят по принятому порогу;
- подпись и SBOM относятся к развёрнутому digest;
- admission-политики проверены на системных namespace;
- rollback не возвращает уязвимый образ без предупреждения.
