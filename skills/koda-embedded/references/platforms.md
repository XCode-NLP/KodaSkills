# Платформы и инструменты

Навык помогает выбрать плату, окружение сборки и закрепить версии так, чтобы прошивка собиралась воспроизводимо. Перед работой уточни задачу, плату и ограничения по питанию, интерфейсам и объёму памяти.

## Шаг 1. Определи плату и микроконтроллер

Проверь установленные инструменты, подключённые устройства и доступные платы:

```sh
pio --version
arduino-cli version
pio boards
pio device list
arduino-cli board list
arduino-cli core list
```

Что выяснить до написания кода:

- микроконтроллер и архитектуру: AVR (ATmega328P, ATmega2560), Xtensa (ESP32, ESP32-S2/S3), RISC-V (ESP32-C3/C6, RP2040 — Cortex-M0+), ARM Cortex-M (STM32);
- логический уровень: 3,3 В у ESP32, ESP8266, RP2040, STM32; 5 В у классических Arduino Uno/Nano/Mega;
- объём flash и SRAM, наличие PSRAM (у части модулей ESP32 и ESP32-S3), число GPIO и АЦП;
- наличие Wi-Fi, BLE, USB, количество UART, поддержку deep sleep и RTC GPIO;
- тип загрузчика и способ прошивки: USB-UART (CH340, CP2102, FTDI), встроенный USB (ESP32-S2/S3/C3/C6, RP2040), внешний программатор (ST-Link, ESP-Prog);
- требования к питанию, корпусу, температуре и сертификации.

Не путай платы по названию: у разных ревизий одной платы могут отличаться распиновка, наличие PSRAM, тип USB-UART и подтяжки. Сверяй распиновку и схему с документацией производителя платы и даташитом микроконтроллера.

### Типовые семейства

| Семейство | Микроконтроллер | Логика | Память | Особенности |
|---|---|---|---|---|
| Arduino Uno | ATmega328P | 5 В | 32 КБ flash, 2 КБ SRAM, 1 КБ EEPROM | 16 МГц, 10-битный ADC, нет Wi-Fi |
| Arduino Nano | ATmega328P | 5 В | как у Uno | компактный форм-фактор, часто клон с CH340 |
| Arduino Mega | ATmega2560 | 5 В | 256 КБ flash, 8 КБ SRAM | много GPIO, несколько UART |
| Arduino Leonardo/Micro | ATmega32U4 | 5 В | 32 КБ flash, 2,5 КБ SRAM | встроенный USB |
| ESP32 | ESP32-D0WD и варианты | 3,3 В | 520 КБ SRAM + flash, опционально PSRAM | Wi-Fi, BLE, dual core, ADC2 конфликтует с Wi-Fi |
| ESP32-S2/S3 | ESP32-S2, ESP32-S3 | 3,3 В | S2 — одно ядро, S3 — dual core | встроенный USB, у S3 больше GPIO и PSRAM |
| ESP32-C3/C6 | RISC-V | 3,3 В | flash/SRAM по модели | C3 — Wi-Fi/BLE, C6 — Wi-Fi 6 и 802.15.4 (Thread/Zigbee) |
| ESP8266 | ESP8266EX | 3,3 В | 4 МБ flash, 80 КБ DRAM | Wi-Fi, один ADC 0–1 В, deep sleep требует GPIO16→RST |
| RP2040 | Cortex-M0+ dual core | 3,3 В | 264 КБ SRAM, внешняя flash | PIO, 12-битный ADC, USB |
| STM32 | Cortex-M0+/M3/M4/M7 | 3,3 В | зависит от модели | HAL/LL, CubeMX, SWD, богатая периферия |

Точные характеристики, распиновку и ограничения по току выводов смотри в даташите и документации производителя платы.

### Выбор платы

- Для простой автоматизации на 5 В подойдёт Arduino Uno/Nano; для сетевых функций — ESP32 или ESP8266.
- Для батарейного устройства важны ток deep sleep, наличие RTC GPIO и потребление стабилизатора.
- Для задач с USB, камерой или большим объёмом буферов выбирай ESP32-S3 или RP2040, проверив доступность PSRAM и пинов.
- Для промышленной периферии и строгих требований к реальному времени рассмотри STM32 или ESP-IDF с FreeRTOS.
- Учитывай число пинов с аппаратной поддержкой нужного интерфейса (UART, SPI, I2C, PWM) и конфликты пинов с flash, USB и strapping-выводами.

## Шаг 2. Arduino IDE и arduino-cli

В Arduino IDE установи ядро платы через менеджер плат и проверь версию ядра. Для ESP32 и ESP8266 добавь URL пакетов из официальной документации:

- ESP32: `https://espressif.github.io/arduino-esp32/package_esp32_index.json`;
- ESP8266: `https://arduino.esp8266.com/stable/package_esp8266com_index.json`.

`arduino-cli` полезен в терминале и CI:

```sh
arduino-cli core update-index
arduino-cli core search esp32
arduino-cli core install esp32:esp32
arduino-cli board list
arduino-cli compile --fqbn esp32:esp32:esp32
arduino-cli upload -p /dev/cu.usbserial-0001 --fqbn esp32:esp32:esp32
arduino-cli monitor -p /dev/cu.usbserial-0001 -c baudrate=115200
```

Имена FQBN и параметры платы проверяй через `arduino-cli board details -b <fqbn>` и документацию ядра. Для плат с встроенным USB учитывай настройку USB CDC on Boot: без неё `Serial` может быть не виден в мониторе порта.

## Шаг 3. PlatformIO

PlatformIO хранит конфигурацию в `platformio.ini` и собирает каждое окружение отдельно. Пример для ESP32, AVR и тестов на ПК лежит в [примере конфигурации](../assets/platformio.ini).

Ключевые параметры:

```ini
[env:esp32dev]
platform = espressif32
board = esp32dev
framework = arduino
monitor_speed = 115200
lib_deps =
    knolleary/PubSubClient@^2.8
```

- `platform` — платформа и её версия; для воспроизводимости закрепляй версию (`platform = espressif32@<версия>`), а не используй плавающую.
- `board` — идентификатор платы из `pio boards`; точное имя проверяй командой, а не угадывай.
- `framework` — `arduino` или `espidf`; для сложных проектов ESP32 используй ESP-IDF, для быстрого старта — Arduino.
- `lib_deps` — библиотеки с закреплёнными версиями.
- `monitor_speed` — скорость монитора порта, должна совпадать с `Serial.begin()`.
- `upload_port` и `upload_protocol` — порт и протокол загрузки; для OTA по сети используется `upload_protocol = espota` и IP-адрес в `upload_port`.
- `build_flags` — флаги компилятора и макросы (например, `-DDEBUG`).
- `board_build.partitions` и `board_build.filesystem` — таблица разделов и образ файловой системы.

Основные команды:

```sh
pio run
pio run -e esp32dev
pio run -e esp32dev -t upload
pio run -t uploadfs
pio device monitor -b 115200
pio run -t clean
pio pkg list
pio pkg outdated
pio lib search <имя>
pio test -e native
```

Для OTA через PlatformIO:

```ini
[env:esp32dev_ota]
platform = espressif32
board = esp32dev
framework = arduino
upload_protocol = espota
upload_port = 192.168.1.50
upload_flags =
    --port=3232
    --auth=ota-password
```

Прошивка должна принимать OTA (например, через `ArduinoOTA` или HTTP OTA) и быть доступна по сети. Не храни пароль OTA в открытом виде в репозитории — передавай его через переменную окружения или локальный файл, исключённый из Git.

## Шаг 4. Версии ядер и совместимость

Версии ядер влияют на API. Например, в Arduino-ESP32 3.x удалены `ledcSetup()` и `ledcAttachPin()`, а вместо них используются `ledcAttach()` и `ledcWrite(pin, duty)`; изменились и некоторые функции ADC. Перед обновлением ядра:

1. Прочитай руководство по миграции и список изменений ядра на официальном сайте.
2. Проверь, поддерживает ли используемая библиотека новую версию ядра.
3. Собери проект в отдельном окружении и проверь на стенде.

Определяй версию установленного ядра командами `arduino-cli core list`, `pio pkg list` и выводом сборки, а не по памяти. В коде для ESP32 версию Arduino-ядра можно проверить макросами `ESP_ARDUINO_VERSION` и `ESP.getSdkVersion()`; для ESP8266 — `ESP.getCoreVersion()`. Точные макросы и функции сверяй с документацией своей версии.

## Шаг 5. Альтернативы Arduino

- **MicroPython** — быстрый старт на ESP32, ESP8266 и RP2040, REPL, `mpremote`; подходит для прототипов, но медленнее и требовательнее к памяти, а сборка мусора даёт паузы. Прошивку ставят через `esptool`, после чего работают с файловой системой.
- **ESP-IDF** — официальный фреймворк Espressif на C/CMake/FreeRTOS: `idf.py menuconfig`, `idf.py build`, `idf.py flash monitor`. Нужен для сложных проектов, точного управления питанием, компонентов и безопасности. В PlatformIO доступен как `framework = espidf`, также есть расширение для VS Code.
- **Rust** — `esp-hal`, `esp-idf-svc`, `embassy` для ESP32 и RP2040; строгая типизация и безопасность памяти, но меньше готовых примеров и библиотек.
- **Arduino-совместимые ядра для RP2040 и STM32** — `arduino-pico` (Raspberry Pi Pico) и `Arduino_Core_STM32`; проверяй поддержку конкретной платы и периферии.

Для любого альтернативного окружения фиксируй версии инструментов и фреймворка в конфигурации проекта и проверяй совместимость по официальной документации.
