---
name: koda-observability
description: "Используй при настройке мониторинга и наблюдаемости: Zabbix, Grafana, Prometheus и экспортёры, дашборды и панели, алертинг и правила, сбор логов, метрики и трассировка, разбор инцидентов по данным мониторинга."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [мониторинг, zabbix, grafana, prometheus, наблюдаемость]
---

# Мониторинг и наблюдаемость

Сначала определи, какие системы мониторинга уже используются, и их версии. Не меняй работающую схему вслепую и не дублируй уже собираемые метрики.

## Инвентаризация

Проверь установленные компоненты, версии и источники данных:

```sh
zabbix_server -V; zabbix_agent2 -V; zabbix_get -V; zabbix_sender -V
grafana cli -v || grafana-server -v
curl -fsS http://127.0.0.1:3000/api/health
prometheus --version; promtool --version; alertmanager --version
curl -fsS http://127.0.0.1:9090/-/healthy
```

Найди экспортёры (`node_exporter`, `cAdvisor`, `blackbox_exporter`, экспортёры приложений), источники данных Grafana (`GET /api/datasources`), файлы правил и конфигурации (`prometheus.yml`, `alertmanager.yml`, `grafana.ini`, каталоги `provisioning/`, `/etc/zabbix/`). Версии и уязвимости не бери из памяти: сверяй по официальной документации и базам уязвимостей.

## Основы и метрики

[Основы наблюдаемости](references/fundamentals.md): метрики, журналы и трассировки, SLI/SLO и бюджет ошибок, разумный объём данных и кардинальность метрик.

## Zabbix

[Руководство по Zabbix](references/zabbix.md): архитектура, установка и обновление, шаблоны, элементы данных, триггеры, макросы, пользовательские параметры, low-level discovery, действия, эскалации, обслуживание, `zabbix_get`/`zabbix_sender`, очередь, API, безопасность и резервное копирование. Пример: [пользовательские параметры агента](assets/zabbix-agent2-userparameters.conf).

## Prometheus и экспортёры

[Руководство по Prometheus](references/prometheus.md): модель данных, `scrape_configs`, обнаружение сервисов, перемаркировка, экспортёры, PromQL, правила записи и оповещения, Alertmanager, федерация, удалённая запись, `promtool`, безопасность. Примеры: [конфигурация](assets/prometheus.yml), [правила](assets/alert-rules.yml), [Alertmanager](assets/alertmanager.yml), [тест правил](assets/promtool-rules-test.yml).

## Grafana

[Руководство по Grafana](references/grafana.md): источники данных, дашборды как код, настройка через файлы, JSON-модель и API, переменные, визуализации, оповещения, аннотации, снимки, плагины, права, аутентификация, резервное копирование и типичные ошибки. Примеры: [источники данных](assets/grafana-datasources.yml), [поставщик дашбордов](assets/grafana-dashboards.yml).

## Журналы и трассировки

[Журналы и трассировки](references/logs-traces.md): Loki, Promtail и Alloy, LogQL, связка метрик и журналов, OpenTelemetry, Jaeger и Tempo, корреляция по `trace_id`, хранение и стоимость. Примеры: [Alloy](assets/alloy-loki.alloy), [коллектор OpenTelemetry](assets/otel-collector.yml).

## Оповещения и дежурства

[Оповещения и дежурства](references/alerting-oncall.md): на что оповещать, пороги и длительность, шумные оповещения, руководства по реагированию, каналы уведомлений. Разбор инцидента без поиска виноватых — навык `blameless-postmortem`.

## Диагностика инцидентов

[Диагностика инцидентов](references/incident-diagnostics.md): порядок действий, чтение графиков, поиск по журналам, корреляция, типичные признаки и отчёт. Сетевой дамп разбирай навыком `koda-tshark`, устойчивость Kafka — `kafka-resilience`, резервное копирование — `backup-restore-drill`.

## Проверка результата

Проверь синтаксис конфигураций (`promtool check config`, `promtool check rules`, `otelcol validate --config`, `amtool check-config`), валидность JSON дашбордов и доступность целей (`/api/v1/targets`, `/api/health`). В отчёте перечисли изменённые файлы, проверки и то, что выполнить не удалось.
