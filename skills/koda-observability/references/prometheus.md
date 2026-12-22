# Prometheus, экспортёры и Alertmanager

Руководство описывает сбор метрик, PromQL, правила, оповещения и эксплуатацию Prometheus. Перед правками проверь версию и сверяйся с документацией: <https://prometheus.io/docs/prometheus/latest/> и <https://prometheus.io/docs/alerting/latest/>.

## Версия и проверка

```sh
prometheus --version
promtool --version
alertmanager --version
curl -fsS http://127.0.0.1:9090/-/healthy
curl -fsS http://127.0.0.1:9090/-/ready
curl -fsS http://127.0.0.1:9090/api/v1/status/buildinfo
```

Полезные эндпоинты для диагностики: `/api/v1/targets` (состояние целей и последняя ошибка), `/api/v1/rules` (правила), `/api/v1/alerts` (активные оповещения), `/api/v1/status/runtimeinfo`, `/api/v1/status/tsdb`, `/metrics` (собственные метрики Prometheus), `/-/reload` (перезагрузка конфигурации при включённом `--web.enable-lifecycle`).

## Модель данных

- Временной ряд определяется именем метрики и набором меток (`metric{label="value"}`).
- Значение — число с плавающей точкой и метка времени. Гистограммы и счётчики хранятся как отдельные серии.
- Типы метрик: **counter** (монотонно растёт), **gauge** (произвольное значение), **histogram** (бакеты `_bucket` с `le`, `_sum`, `_count`), **summary** (квантили считаются на клиенте).
- Служебные метрики опроса: `up` (1 — цель доступна, 0 — нет), `scrape_duration_seconds`, `scrape_samples_scraped`, `scrape_samples_post_metric_relabeling`, `scrape_series_added`.
- Соглашения об именах: `_total` для счётчиков, единицы в имени (`_seconds`, `_bytes`), `_info` для информационных метрик.
- Не используй метки с неограниченным числом значений (идентификаторы, URL, сообщения ошибок). Кардинальность — главный источник проблем с памятью и скоростью запросов.

## Конфигурация и `scrape_configs`

Основные разделы `prometheus.yml`:

- `global`: `scrape_interval`, `evaluation_interval`, `scrape_timeout`, `external_labels`;
- `rule_files`: пути к файлам правил;
- `alerting`: список Alertmanager (`alertmanagers`, `static_configs`, `scheme`, `timeout`, `api_version`, `relabel_configs`);
- `scrape_configs`: задания опроса.

Поля задания:

| Поле                                                                                                 | Назначение                             |
|------------------------------------------------------------------------------------------------------|----------------------------------------|
| `job_name`                                                                                           | имя задания, попадает в метку `job`    |
| `scrape_interval`, `scrape_timeout`                                                                  | интервал и таймаут опроса              |
| `metrics_path`, `scheme`                                                                             | путь и схема                           |
| `params`                                                                                             | параметры запроса                      |
| `static_configs`                                                                                     | статические цели                       |
| `file_sd_configs`, `http_sd_configs`, `dns_sd_configs`, `kubernetes_sd_configs`, `consul_sd_configs` | обнаружение целей                      |
| `relabel_configs`                                                                                    | перемаркировка до опроса               |
| `metric_relabel_configs`                                                                             | перемаркировка после опроса, до записи |
| `honor_labels`, `honor_timestamps`                                                                   | доверять меткам и времени цели         |
| `basic_auth`, `authorization`, `oauth2`, `tls_config`                                                | аутентификация и TLS                   |
| `sample_limit`, `label_limit`, `target_limit`, `body_size_limit`                                     | ограничения на объём и число меток     |

Проверяй конфигурацию перед перезагрузкой:

```sh
promtool check config /etc/prometheus/prometheus.yml
```

Перезагрузка без перезапуска: `kill -HUP <pid>` или `POST /-/reload` при `--web.enable-lifecycle`. Если конфигурация некорректна, Prometheus сохраняет старую.

## Обнаружение сервисов и перемаркировка

При обнаружении сервисов Prometheus создаёт служебные метки `__meta_*`, а также `__address__`, `__scheme__`, `__metrics_path__`, `__param_*`. После перемаркировки служебные метки с префиксом `__` удаляются, если не перенесены в обычные.

Действия `relabel_configs` и `metric_relabel_configs`:

- `replace` (по умолчанию) — подставить значение по шаблону;
- `keep`, `drop` — оставить или отбросить цель или серию;
- `hashmod` — распределить по шардам;
- `labelmap` — перенести набор меток;
- `labeldrop`, `labelkeep` — удалить или оставить метки;
- `lowercase`, `uppercase` — изменить регистр;
- `keepequal`, `dropequal` — сравнить значения меток (проверь поддержку в версии).

Поля правила: `source_labels`, `separator`, `regex` (RE2, по умолчанию якорный), `target_label`, `replacement`, `modulus`, `action`.

Примеры:

```yaml
relabel_configs:
  # Оставить только цели с ролью app
  - source_labels: [__meta_filepath]
    regex: '/etc/prometheus/targets/app-.*\.json'
    action: keep
  # Добавить метку окружения из служебной метки
  - source_labels: [__meta_kubernetes_namespace]
    target_label: namespace

metric_relabel_configs:
  # Убрать метки с высокой кардинальностью
  - action: labeldrop
    regex: 'user_id|request_id'
  # Отбросить ненужные метрики
  - source_labels: [__name__]
    regex: 'go_gc_duration_seconds.*'
    action: drop
```

Диагностика обнаружения: `promtool check service-discovery prometheus.yml <job_name>`, страница `/service-discovery` (если включена в версии), `/api/v1/targets`.

## Экспортёры

- **node_exporter** — метрики ОС, порт 9100. Основные серии: `node_cpu_seconds_total`, `node_memory_MemAvailable_bytes`, `node_memory_MemTotal_bytes`, `node_filesystem_avail_bytes`, `node_filesystem_files_free`, `node_load1`, `node_disk_io_time_seconds_total`, `node_network_receive_bytes_total`, `node_netstat_Tcp_RetransSegs`. Управляй наборами коллекторов (`--collector.*`), для кастомных метрик используй textfile collector.
- **cAdvisor** — метрики контейнеров, обычно порт 8080 или `/metrics/cadvisor` на kubelet. Серии: `container_cpu_usage_seconds_total`, `container_cpu_cfs_throttled_seconds_total`, `container_memory_working_set_bytes`, `container_memory_rss`, `container_network_receive_bytes_total`, `container_fs_usage_bytes`. Проверяй, что смонтированы нужные каталоги хоста и что метрики не дублируются.
- **blackbox_exporter** — активные проверки (HTTP, TCP, ICMP, DNS), порт 9115, запрос через `/probe?module=http_2xx&target=...`. Метрики: `probe_success`, `probe_duration_seconds`, `probe_http_status_code`, `probe_ssl_earliest_cert_expiry`, `probe_dns_lookup_time_seconds`. Модули описываются в конфигурации экспортёра.
- **Pushgateway** — приём метрик от короткоживущих заданий. Помни, что Pushgateway не удаляет метрики автоматически и искажает агрегацию `up`; используй для batch-заданий и очищай старые группы.
- **Экспортёры приложений и БД**: `postgres_exporter`, `mysqld_exporter`, `redis_exporter`, `nginx-prometheus-exporter`, `snmp_exporter`, `windows_exporter`, `jmx_exporter` и другие. Проверяй версию, права пользователя БД, набор метрик и кардинальность.
- Экспортёры не должны быть публично доступны: слушай на localhost или закрывай сетью и `--web.config.file` с TLS и аутентификацией.

Инструментирование приложений:

- используй официальные клиентские библиотеки Prometheus для своего языка;
- отдавай `/metrics` по HTTP, не смешивай с бизнес-API;
- для задержек используй гистограммы с бакетами под свой SLO, а не summary;
- не добавляй в метки `user_id`, `request_id`, `trace_id`, полный путь с идентификаторами;
- для многопроцессных серверов (gunicorn, uWSGI) включай multiprocess-режим клиентской библиотеки;
- проверяй формат метрик через `promtool check metrics --extended < metrics.txt`.

## PromQL

Селекторы и модификаторы:

```promql
http_requests_total{job="app", status=~"5.."}
http_request_duration_seconds_bucket{service="api"}[5m]
rate(http_requests_total{job="app"}[5m])
rate(http_requests_total{job="app"}[5m] offset 1w)
sum by (service) (rate(http_requests_total{status=~"5.."}[5m]))
```

- Матчеры: `=`, `!=`, `=~`, `!~` (регулярные выражения RE2, якорные).
- Диапазонный вектор: `[5m]`, подзапрос `[1h:5m]`.
- Модификаторы: `offset 1h` (сравнение с прошлым), `@ 1609746113` (фиксация времени), `bool` для булевых операций, `on(...)`, `ignoring(...)`, `group_left`, `group_right`.
- Агрегации: `sum`, `avg`, `min`, `max`, `count`, `count_values`, `stddev`, `stdvar`, `topk`, `bottomk`, `quantile`, `group` с `by (...)` или `without (...)`.

Ключевые функции:

| Функция                                                                                                     | Когда использовать                                                   |
|-------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------|
| `rate(v[5m])`                                                                                               | скорость роста счётчика в секунду; нужно минимум два образца в окне  |
| `irate(v[5m])`                                                                                              | скорость по последним двум образцам; для графиков, не для оповещений |
| `increase(v[5m])`                                                                                           | прирост счётчика за окно с экстраполяцией                            |
| `delta(v[5m])`, `idelta(v[5m])`                                                                             | изменение gauge                                                      |
| `deriv(v[5m])`                                                                                              | скорость изменения gauge по линейной регрессии                       |
| `changes(v[5m])`, `resets(v[5m])`                                                                           | число изменений и сбросов счётчика                                   |
| `histogram_quantile(0.95, ...)`                                                                             | квантиль по бакетам гистограммы                                      |
| `histogram_fraction(0, 0.3, ...)`                                                                           | доля наблюдений в диапазоне                                          |
| `histogram_avg`, `histogram_count`, `histogram_sum`                                                         | работа с нативными гистограммами                                     |
| `absent(v)`, `absent_over_time(v[5m])`                                                                      | сигнал об отсутствии серии                                           |
| `present_over_time(v[5m])`                                                                                  | сигнал о наличии серии                                               |
| `label_replace`, `label_join`                                                                               | изменение меток в запросе                                            |
| `clamp_min`, `clamp_max`, `round`                                                                           | ограничение и округление                                             |
| `sort`, `sort_desc`, `topk`, `bottomk`                                                                      | сортировка и отбор                                                   |
| `predict_linear(v[1h], 4*3600)`                                                                             | прогноз линейного тренда                                             |
| `avg_over_time`, `min_over_time`, `max_over_time`, `sum_over_time`, `count_over_time`, `quantile_over_time` | агрегация по окну                                                    |
| `time()`, `vector()`, `scalar()`                                                                            | время и преобразование значений                                      |

Типичные запросы:

```promql
# Доля ошибок 5xx
sum by (service) (rate(http_requests_total{status=~"5.."}[5m]))
/
sum by (service) (rate(http_requests_total[5m]))

# p95 задержки по сервисам
histogram_quantile(
  0.95,
  sum by (service, le) (rate(http_request_duration_seconds_bucket[5m]))
)

# Топ-5 экземпляров по CPU
topk(5, sum by (instance) (rate(node_cpu_seconds_total{mode!="idle"}[5m])))

# Свободное место на дисках меньше 10%
(node_filesystem_avail_bytes / node_filesystem_size_bytes) < 0.1

# Нет данных от цели
absent(up{job="app"})
```

Ошибки и ограничения:

- `rate()` и `increase()` неприменимы к gauge; для них используй `delta()` или `deriv()`.
- Окно `rate()` должно быть больше интервала опроса (ориентир — не меньше четырёх интервалов), иначе результат шумит или пуст.
- `increase()` экстраполирует значения, поэтому результат может быть дробным.
- Не усредняй квантили: `avg(histogram_quantile(...))` некорректен. Сначала суммируй бакеты, затем считай квантиль.
- У гистограммы должен быть бакет `le="+Inf"`; при суммировании сохраняй метку `le`.
- `absent()` возвращает 1, только если серия отсутствует; для составных выражений проверяй, что метки результата ожидаемы.
- `topk()` по сырым сериям с высокой кардинальностью дорог: сначала агрегируй, потом отбирай.
- Деление на ноль даёт `NaN`/`Inf`; используй `clamp_min` или проверяй знаменатель.

## Правила записи

Правила записи (recording rules) вычисляют часто используемые выражения и сохраняют результат как новую метрику.

```yaml
groups:
  - name: app.rules
    interval: 30s
    rules:
      - record: job:http_requests:rate5m
        expr: sum by (job, service) (rate(http_requests_total[5m]))
```

- Именование: `уровень:метрика:операция`, например `job:http_requests:rate5m`.
- Группируй правила по смыслу и интервалу; тяжёлые правила выноси в отдельные группы.
- Не записывай то, что дешевле посчитать в запросе; не дублируй правила между группами.
- Проверяй: `promtool check rules /etc/prometheus/rules/*.yml`.
- Для правил записи и оповещений пиши unit-тесты (см. `promtool test rules`).

## Правила оповещения и Alertmanager

Правило оповещения:

```yaml
- alert: HighErrorRate
  expr: |
    sum by (service) (rate(http_requests_total{status=~"5.."}[5m]))
    /
    sum by (service) (rate(http_requests_total[5m])) > 0.05
  for: 5m
  keep_firing_for: 5m
  labels:
    severity: warning
    team: platform
  annotations:
    summary: "Доля ошибок 5xx выше 5% в {{ $labels.service }}"
    description: "Текущее значение: {{ $value | humanizePercentage }}"
    runbook_url: "https://runbooks.example.com/high-error-rate"
```

- `for` — сколько условие должно держаться до перехода в firing; `keep_firing_for` — сколько ещё держать после исчезновения условия (проверь поддержку в версии).
- В `annotations` используй `{{ $labels.* }}`, `{{ $value }}` и функции шаблонов Alertmanager (`humanize`, `humanizePercentage`, `humanizeDuration`, `printf`).
- Добавляй в метки `severity`, `team`, `service`, `environment`: по ним строится маршрутизация и группировка.
- Метрика `ALERTS{alertstate="firing"}` показывает активные оповещения; `ALERTS_FOR_STATE` хранит время начала.
- Не дублируй одно и то же правило в Prometheus и в Grafana: у каждого оповещения должен быть один владелец.

Alertmanager:

- **Маршрутизация** (`route`): дерево маршрутов, `receiver`, `matchers`, `continue`, `routes`. Корневой маршрут должен совпадать со всеми оповещениями.
- **Группировка**: `group_by` (например, `alertname`, `service`, `environment`), `group_wait` (задержка первой отправки), `group_interval` (интервал обновлений), `repeat_interval` (повтор).
- **Получатели** (`receivers`): email, webhook, Slack, PagerDuty, Telegram, Opsgenie, Teams и другие; секреты передавай через `*_file`, а не в открытом виде.
- **Подавление** (`inhibit_rules`): `source_matchers`, `target_matchers`, `equal`. Например, подавляй предупреждения, пока сработало критичное оповещение по тому же сервису.
- **Временные интервалы** (`time_intervals`) и `mute_time_intervals`/`active_time_intervals` для дежурных и рабочих часов.
- **Молчание** (silence): через веб-интерфейс, API `/api/v2/silences` или `amtool silence add`; задавай срок и причину.
- **Проверка**: `amtool check-config alertmanager.yml`, `amtool alert add`, `amtool silence add`, API `/api/v2/alerts`, `/api/v2/status`, `/-/reload`.
- **Отказоустойчивость**: кластеризация через `--cluster.peer`, одинаковый конфиг и часы на узлах.
- **Шаблоны уведомлений**: выноси в `templates`, проверяй рендеринг тестовым оповещением. Уведомление должно содержать суть, сервис, важность, значение, ссылку на руководство и дашборд.
- **Сторожевой сигнал** (dead man's switch): правило, которое всегда в firing и отправляется в отдельный канал; отсутствие уведомлений сигнализирует о поломке самой системы оповещения.

## Федерация и удалённое хранилище

- **Федерация** — сбор агрегированных метрик с других серверов Prometheus через `/federate?match[]=...`. На принимающей стороне это обычное задание с `metrics_path: /federate`, `params.match[]` и `honor_labels: true`. Федерация не предназначена для пересылки всех сырых меток с высокой кардинальностью.
- **Удалённая запись** (`remote_write`) — отправка метрик во внешнее хранилище (Thanos, Mimir, VictoriaMetrics, Grafana Cloud и др.). Настраивай `url`, `queue_config` (`capacity`, `max_shards`, `max_samples_per_send`), `write_relabel_configs`, таймауты и ретраи; следи за очередью и ошибками отправки.
- **Удалённое чтение** (`remote_read`) — запросы к внешнему хранилищу через Prometheus; учитывай задержки и доступность.
- **Локальное хранилище**: `--storage.tsdb.path`, `--storage.tsdb.retention.time` (по умолчанию 15d), `--storage.tsdb.retention.size`. Если заданы оба лимита, срабатывает тот, который достигнут раньше. Храни TSDB на локальном диске (NFS не поддерживается), следи за WAL, компакцией и свободным местом; для резервной копии используй снимок TSDB.
- **Административные операции**: снимок TSDB (`POST /api/v1/admin/tsdb/snapshot`), удаление серий (`POST /api/v1/admin/tsdb/delete_series`), `promtool tsdb analyze`, `promtool tsdb list`, `promtool tsdb dump`. Включай `--web.enable-admin-api` только за аутентификацией.

## `promtool`

```sh
promtool check config prometheus.yml
promtool check rules rules/*.yml
promtool check service-discovery prometheus.yml <job>
promtool check metrics --extended < metrics.txt
promtool test rules tests/rules-test.yml
promtool query instant http://localhost:9090 'up'
promtool query range --start=-1h --step=1m http://localhost:9090 'up'
```

Unit-тест правил описывает `rule_files`, `evaluation_interval` и список `tests` с `interval`, `input_series`, `promql_expr_test` и `alert_rule_test`. Пример лежит в [assets/promtool-rules-test.yml](../assets/promtool-rules-test.yml). Запускай `promtool test rules` в CI вместе с `promtool check config` и `promtool check rules`.

## Безопасность и ограничения

- У Prometheus по умолчанию нет аутентификации. Закрывай его сетью, обратным прокси или `--web.config.file` (TLS, basic auth, заголовки). Не публикуй наружу.
- Ограничивай `--web.listen-address`; не включай `--web.enable-lifecycle` и `--web.enable-admin-api` без защиты.
- Секреты в конфигурации храни в файлах с ограниченными правами или в `*_file`-параметрах; не коммить токены в репозиторий.
- Задавай `sample_limit`, `label_limit`, `target_limit`, `body_size_limit`, удаляй лишние метки через `metric_relabel_configs`.
- Используй TLS и аутентификацию для опроса целей (`tls_config`, `basic_auth`, `authorization`, `oauth2`), проверяй сертификаты.
- Следи за версиями и уязвимостями по бюллетеням Prometheus, GitHub Security Advisories и NVD; не опирайся на фиксированные перечни CVE.
- Резервное копирование: конфигурация, правила, дашборды и снимки TSDB (если они нужны). Проверяй восстановление на тестовом контуре; общие принципы — в навыке `backup-restore-drill`.

## Проверка результата

- [ ] `promtool check config` и `promtool check rules` проходят без ошибок.
- [ ] `promtool test rules` подтверждает логику правил и оповещений.
- [ ] В `/api/v1/targets` нет недоступных целей без объяснимой причины.
- [ ] Нет роста кардинальности и числа серий выше ожидаемого.
- [ ] Alertmanager принимает конфигурацию и доставляет тестовое уведомление.
- [ ] В уведомлениях есть ссылка на руководство по реагированию.
