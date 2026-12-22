# Официальные источники и проверка версий

Навык не фиксирует актуальные версии и уязвимости: они меняются быстро. Используй этот список, чтобы определить установленные версии и сверить факты по первоисточникам.

## Как определить установленные версии

- **Home Assistant**: версия видна в **Настройки → О системе** (или в журнале при запуске). Для контейнера проверь тег образа и вывод `docker inspect`. Для Supervised и Core — версию пакета и окружения.
- **Zigbee2MQTT**: версия публикуется в топике `zigbee2mqtt/bridge/info` (поля `version`, версии `zigbee-herdsman` и конвертеров) и отображается в интерфейсе.
- **Координатор Zigbee**: модель и версия прошивки видны в `zigbee2mqtt/bridge/info` и на странице устройства координатора; прошивку проверяй по инструкции производителя адаптера.
- **MQTT-брокер**: версия Mosquitto видна в журнале или командой `mosquitto -h`.
- **Устройства Zigbee**: версия прошивки видна в интерфейсе Zigbee2MQTT и в атрибутах устройства; для OTA-обновлений используй встроенные проверки.
- **Интеграции**: список установленных интеграций и пользовательских компонентов смотри в **Настройки → Устройства и службы**; HACS показывает установленные компоненты и доступные обновления.
- **Шлюзы и экосистемы**: версии прошивок шлюзов Aqara, Tuya, SmartThings, Xiaomi смотри в родных приложениях и в диагностических данных интеграций Home Assistant.
- **Приложения Home Assistant OS**: версии и обновления видны в **Настройки → Приложения**.

Перед изменениями фиксируй текущие версии в заметках или отчёте: это поможет при откате и поиске причины проблемы.

## Home Assistant

- Основная документация: https://www.home-assistant.io/docs/
- Установка и типы установки: https://www.home-assistant.io/installation/ и https://www.home-assistant.io/installation/how-home-assistant-runs/
- Интеграции: https://www.home-assistant.io/integrations/
- Автоматизации: https://www.home-assistant.io/docs/automation/
- Шаблоны: https://www.home-assistant.io/docs/configuration/templating/
- Скрипты и сцены: https://www.home-assistant.io/docs/script/ и https://www.home-assistant.io/docs/scene/
- Помощники: https://www.home-assistant.io/integrations/#helper
- Резервные копии: https://www.home-assistant.io/common-tasks/general/backups/
- Удалённый доступ: https://www.home-assistant.io/docs/configuration/remote/
- Recorder: https://www.home-assistant.io/integrations/recorder/
- Matter: https://www.home-assistant.io/integrations/matter/ и https://www.home-assistant.io/connectivity/matter/
- Thread: https://www.home-assistant.io/integrations/thread/
- HomeKit Bridge: https://www.home-assistant.io/integrations/homekit/
- HomeKit Device: https://www.home-assistant.io/integrations/homekit_controller/
- Google Home: https://www.home-assistant.io/integrations/google_assistant/
- Tuya: https://www.home-assistant.io/integrations/tuya/
- SmartThings: https://www.home-assistant.io/integrations/smartthings/
- Xiaomi Home: https://www.home-assistant.io/integrations/xiaomi_miio/
- Aqara: https://www.home-assistant.io/integrations/aqara/
- ZHA: https://www.home-assistant.io/integrations/zha/
- Z-Wave JS: https://www.home-assistant.io/integrations/zwave_js/
- Безопасность: https://www.home-assistant.io/security/

## Zigbee2MQTT

- Документация: https://www.zigbee2mqtt.io/guide/
- Начало работы: https://www.zigbee2mqtt.io/guide/getting-started/
- Настройка: https://www.zigbee2mqtt.io/guide/configuration/
- Адаптеры: https://www.zigbee2mqtt.io/guide/adapters/
- Поддерживаемые устройства: https://www.zigbee2mqtt.io/supported-devices/
- MQTT-топики и сообщения: https://www.zigbee2mqtt.io/guide/usage/mqtt_topics_and_messages.html
- OTA-обновления: https://www.zigbee2mqtt.io/guide/usage/ota_updates.html
- Группы: https://www.zigbee2mqtt.io/guide/usage/groups.html
- Доступность устройств: https://www.zigbee2mqtt.io/guide/configuration/device-availability.html
- Репозиторий прошивок OTA: https://github.com/Koenkk/zigbee-OTA
- Внешние конвертеры: https://www.zigbee2mqtt.io/advanced/more/external_converters.html

## Экосистемы

- Matter: https://www.home-assistant.io/connectivity/matter/
- Apple Home и HomeKit: https://developer.apple.com/apple-home/
- Google Home для разработчиков: https://developers.home.google.com/ и https://console.home.google.com/projects
- Яндекс Smart Home (сторонний компонент): https://github.com/dext0r/yandex_smart_home и https://docs.yaha-cloud.ru/
- Platform API умного дома Яндекса: https://yandex.ru/dev/dialogs/smart-home/
- Tuya для разработчиков: https://iot.tuya.com/ и https://developer.tuya.com/
- Local Tuya (сторонний проект): проверяй актуальный репозиторий проекта через HACS или GitHub
- Aqara: https://www.aqara.com/ и https://store-support.aqara.com/
- SmartThings для разработчиков: https://developer.smartthings.com/
- Xiaomi Home: https://www.home.mi.com/ и руководство по устранению неполадок python-miio
- HACS: https://www.hacs.xyz/docs/

## Уязвимости и безопасные версии

- GitHub Security Advisories: https://github.com/advisories
- NVD: https://nvd.nist.gov/
- CVE.org: https://www.cve.org/
- CISA KEV: https://www.cisa.gov/known-exploited-vulnerabilities-catalog
- Релизы и примечания к выпуску Home Assistant: https://github.com/home-assistant/core/releases
- Релизы Zigbee2MQTT: https://github.com/Koenkk/zigbee2mqtt/releases
- Релизы Mosquitto: https://github.com/eclipse-mosquitto/mosquitto/releases
- Бюллетени производителей устройств и шлюзов: разделы безопасности на официальных сайтах

## Правила сверки

- Не утверждай, что версия безопасна или уязвима, пока не сопоставил её с первоисточником и фактически установленной версией.
- Для каждой находки фиксируй идентификатор, затронутые версии, условия эксплуатации и версию с исправлением.
- Если источники расходятся, отдавай приоритет бюллетеню производителя и указывай это в отчёте.
- Не копируй в навык фиксированные списки CVE и версий: они устаревают.
- Проверяй дату публикации источника и учитывай, что документация Home Assistant обновляется вместе с выпусками.
