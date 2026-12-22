# Docker Compose

Руководство по `compose.yaml` для развёртывания и сопровождения сервисов: профили, тома, сети, healthcheck, переменные окружения, секреты, ресурсы, логирование и безопасность. Правила написания `Dockerfile`, `.dockerignore`, BuildKit и локальной разработки смотри в навыке `docker-pro`; здесь — эксплуатационная сторона.

Версии и уязвимости сверяй с [документацией Docker Compose](https://docs.docker.com/compose/) и [релизами Docker Engine](https://github.com/moby/moby/releases), а также с GitHub Security Advisories и NVD.

## Шаг 1. Проверь версию и окружение

```sh
docker version
docker compose version
docker info
docker compose ls
docker context ls
```

Используй плагин `docker compose` (v2, с пробелом). Старый `docker-compose` (v1) устарел и не поддерживается; не добавляй ключ `version:` верхнего уровня — он устарел в Compose V2 и выдаёт предупреждение.

Проверь, что переменные окружения и файлы проекта видны из правильной директории: Compose ищет `compose.yaml`, `compose.yml`, `docker-compose.yaml` в текущем каталоге и выше, если не указан `-f`.

## Шаг 2. Структура `compose.yaml`

Имя файла — `compose.yaml` (каноническое по спецификации Compose). Базовый пример с безопасными значениями по умолчанию:

```yaml
services:
  api:
    image: registry.example.com/api:1.4.2@sha256:<PIN-ME>
    user: "10001:10001"
    restart: unless-stopped
    read_only: true
    tmpfs:
      - /tmp
    cap_drop:
      - ALL
    security_opt:
      - no-new-privileges:true
    env_file:
      - .env
    environment:
      APP_ENV: production
    secrets:
      - db_password
    depends_on:
      db:
        condition: service_healthy
      migrate:
        condition: service_completed_successfully
    ports:
      - "127.0.0.1:8080:8080"
    healthcheck:
      test: ["CMD-SHELL", "curl -fsS http://127.0.0.1:8080/health/ready || exit 1"]
      interval: 10s
      timeout: 3s
      retries: 5
      start_period: 20s
    deploy:
      resources:
        limits:
          cpus: "0.50"
          memory: 512M
          pids: 256
        reservations:
          cpus: "0.10"
          memory: 128M
    logging:
      driver: json-file
      options:
        max-size: "10m"
        max-file: "3"
    networks:
      - backend

  migrate:
    image: registry.example.com/api:1.4.2@sha256:<PIN-ME>
    profiles: ["tools"]
    command: ["/app/migrate"]
    depends_on:
      db:
        condition: service_healthy
    networks:
      - backend

  db:
    image: postgres:17.2@sha256:<PIN-ME>
    restart: unless-stopped
    environment:
      POSTGRES_PASSWORD_FILE: /run/secrets/db_password
    secrets:
      - db_password
    volumes:
      - db_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U app -d app || exit 1"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 30s
    networks:
      - backend

volumes:
  db_data:

secrets:
  db_password:
    file: ./secrets/db_password.txt

networks:
  backend:
    driver: bridge
```

Теги образов в примере — форма, а не рекомендация конкретной версии; подставляй актуальные теги и дайджесты из реестра.

## Шаг 3. Профили, сервисы и зависимости

- **Профили** позволяют держать отладочные и служебные сервисы в одном файле:

```sh
docker compose --profile tools run --rm migrate
COMPOSE_PROFILES=tools docker compose up -d
docker compose --profile "*" up -d
```

Сервисы без `profiles` запускаются всегда. Явно указанный сервис с профилем запускается без активации профиля, но его зависимости из другого профиля нужно активировать отдельно. Имена профилей — `[a-zA-Z0-9][a-zA-Z0-9_.-]+`.

- **`depends_on`** бывает краткой формой (только порядок запуска) и длинной с условиями `service_started`, `service_healthy`, `service_completed_successfully`. Краткая форма не ждёт готовности сервиса; для баз данных и миграций используй условие и `healthcheck`.
- **Одноразовые задачи** запускай через `docker compose run --rm <service>`, а не через `up`, чтобы не оставлять контейнер.
- **Перезапуск:** `restart: unless-stopped` — для долгоживущих сервисов, `on-failure:5` — для задач с ограничением попыток, `no` — для одноразовых. Не используй `always` без причины: он перезапускает сервис и после ручной остановки.

## Шаг 4. Тома и данные

```sh
docker volume ls
docker volume inspect <project>_db_data
```

- **Именованные тома** (`volumes:` верхнего уровня) — для данных, которые должны переживать пересоздание контейнера.
- **Bind mount** (`./config:/etc/app:ro`) — для конфигурации и локальной разработки; в продакшене осторожнее с правами и путями хоста. Монтируй конфиги только для чтения (`:ro`), если сервис их не меняет.
- **tmpfs** — для временных файлов при `read_only: true` (например, `/tmp`).
- `docker compose down -v` удаляет именованные тома и данные — не запускай без явного намерения. Перед обновлениями и миграциями делай резервную копию данных; методику восстановления проверяй по навыку `backup-restore-drill`.
- Не монтируй `/var/run/docker.sock` в контейнеры без крайней необходимости: это фактически root-доступ к хосту.

## Шаг 5. Сети

- По умолчанию Compose создаёт bridge-сеть проекта; сервисы доступны друг другу по имени сервиса (DNS). Задавай явные сети для изоляции:

```yaml
networks:
  frontend:
  backend:
    internal: true
```

- `internal: true` отключает выход в интернет и публикацию портов для сети; используй для баз данных и внутренних сервисов.
- Публикуй порты только на нужном интерфейсе: `127.0.0.1:8080:8080` вместо `8080:8080`, если сервис не должен быть доступен снаружи. Обратный прокси ставь перед приложением, а не публикуй порт приложения напрямую.
- Не задавай фиксированные `container_name` без необходимости: они мешают масштабированию и конфликтуют при нескольких проектах.

## Шаг 6. Переменные окружения и секреты

- **Интерполяция** в `compose.yaml` — `${VAR}`, `${VAR:-default}`, `${VAR:?error}`. Значения берутся из `.env` в директории проекта, из окружения или из `--env-file`. Не коммить `.env` с секретами; добавь его в `.gitignore` и `.dockerignore`.
- **`env_file`** подключает файл переменных в контейнер; **`environment`** задаёт отдельные переменные. Помни, что переменные окружения видны в `docker inspect` и могут попасть в логи и дампы.
- **Секреты Compose** монтируются в контейнер файлом `/run/secrets/<name>`:

```yaml
secrets:
  db_password:
    file: ./secrets/db_password.txt
  api_token:
    environment: API_TOKEN
```

Подключай их в сервис через `secrets:` и читай из файла (например, `*_FILE` в официальных образах). Не передавай секреты через `build.args` и не храни их в `compose.yaml`. Для продакшена используй внешний менеджер секретов, если он принят в инфраструктуре.

## Шаг 7. Сборка, публикация и обновление образов

```sh
docker compose build --pull
docker compose pull
docker compose push
docker compose up -d --remove-orphans
docker compose ps
docker compose logs -f --tail=200 api
```

- `build:` задаёт `context`, `dockerfile`, `args`, `target`, `tags`; подробности сборки и кэширования — в навыке `docker-pro`.
- Фиксируй образы по тегу и дайджесту; обновляй осознанно, затем пересоздавай контейнеры (`up -d`), а не `restart` — `restart` не подхватывает новый образ.
- `docker compose pull` и `docker compose push` работают с `image:` сервиса; перед `push` выполни `docker login` в реестр.
- `--remove-orphans` удаляет контейнеры сервисов, которых больше нет в файле; проверяй, что не удаляешь чужие контейнеры в том же проекте.
- После обновления проверяй `docker compose ps`, healthcheck-статус и логи.

## Шаг 8. Ограничения ресурсов и логирование

- **CPU и память:** задавай `deploy.resources.limits` (применяются `docker compose up` в не-Swarm режиме), при необходимости — `reservations`. `pids` ограничивает число процессов и защищает от fork-бомб. Учитывай, что приложения вроде JVM или PostgreSQL требуют памяти больше лимита контейнера.
- **Логи:** по умолчанию драйвер `json-file` растёт без ограничений. Задавай `max-size` и `max-file` или драйвер `local`. Для централизованного сбора используй драйверы journald/syslog/fluentd и проверяй ротацию.
- **`ulimits`:** увеличивай `nofile` осознанно, если сервис упирается в лимит дескрипторов.
- **`healthcheck`:** используй `CMD-SHELL` или `CMD` с лёгкой проверкой; `start_period` даёт время на инициализацию, `retries` и `interval` не делай слишком агрессивными.

## Шаг 9. Безопасность

1. **Непривилегированный пользователь:** задавай `user: "UID:GID"` (или пользователя из образа), не запускай процесс от root.
2. **Минимальные права:** `read_only: true` с `tmpfs` для временных каталогов, `cap_drop: ["ALL"]`, `cap_add` только необходимые, `security_opt: ["no-new-privileges:true"]`. Не используй `privileged: true`, `pid: host`, `network_mode: host` и `ipc: host` без обоснования.
3. **Изоляция:** внутренние сети с `internal: true`, публикация портов только на `127.0.0.1`, отдельный пользователь и минимальный набор сервисов.
4. **Образы:** фиксируй версии и дайджесты, обновляй базовые образы, сканируй уязвимости (`docker scout`, `trivy image`), не используй образы из непроверенных источников.
5. **Секреты:** только через `secrets:` или внешний менеджер; не передавай в `environment`, `build.args` и не пиши в `compose.yaml`.
6. **Проверка конфигурации:** перед запуском выполняй `docker compose config --quiet` (проверка синтаксиса и интерполяции) и просматривай `docker compose config` целиком, чтобы увидеть подставленные значения и не утекающие секреты.
7. **Ограничения:** лимиты CPU/памяти/pids, логирование с ротацией, `restart` политика, healthcheck. Для веб-трафика ставь прокси (Nginx, Caddy, Traefik) с TLS и ограничением частоты запросов.

## Диагностика

```sh
docker compose ps -a
docker compose logs --tail=200 <service>
docker compose config --quiet
docker inspect <container> --format '{{.State.Status}} {{.State.ExitCode}}'
docker inspect <container> --format '{{json .State.Health}}'
docker compose exec <service> sh
docker compose run --rm <service> <command>
```

Типовые причины:
- контейнер перезапускается — смотри `logs` и код выхода (`137` — OOM или SIGKILL, `1` — ошибка приложения, `126/127` — команда не найдена или нет прав);
- сервис не видит другой сервис — проверь сеть, имя сервиса, что оба в одной сети, и healthcheck зависимости;
- порт занят — `ss -ltnp` на хосте и `docker compose ps`;
- изменения не применились — `up -d` пересоздаёт контейнер, `restart` нет; проверь, что образ обновлён;
- `docker compose config` падает — незаданная переменная с `${VAR:?}` или синтаксическая ошибка YAML.

## Чек-лист перед сдачей

- [ ] Файл называется `compose.yaml`, ключа `version:` нет, используется `docker compose`.
- [ ] `docker compose config --quiet` проходит, подставленные значения просмотрены.
- [ ] Для сервисов заданы healthcheck, `depends_on` с условиями, `restart`, лимиты ресурсов и ротация логов.
- [ ] Секреты передаются через `secrets:`, `.env` не в Git, переменные не логируются.
- [ ] Контейнеры работают не от root, с `read_only`, `cap_drop`, без лишних привилегий и с изолированными сетями.
- [ ] Образы закреплены по тегу и дайджесту, проверены обновление и резервная копия данных.
