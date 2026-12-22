# Источники и проверка версий

Навык задаёт правила проверки фактов по официальной документации. Не фиксируй в прошивке и советах конкретные версии ядер, библиотек и списки CVE из памяти: они устаревают.

## Как определить фактические версии

```sh
pio --version
pio pkg list
pio boards
arduino-cli version
arduino-cli core list
arduino-cli lib list
```

В коде ESP32 версию Arduino-ядра и SDK можно вывести в журнал:

```cpp
Serial.println(ESP.getSdkVersion());
Serial.println(ESP.getChipModel());
Serial.println(ESP.getChipRevision());
Serial.println(ESP.getFlashChipSize());
```

Макросы вроде `ESP_ARDUINO_VERSION` и функции вроде `ESP.getCoreVersion()` (ESP8266) проверяй в заголовках и документации своей версии ядра. На AVR смотри версию ядра через `arduino-cli core list` и макросы компилятора.

## Где сверять актуальные данные

| Тема | Источник |
|---|---|
| Arduino IDE, платы, API | https://docs.arduino.cc/ |
| Arduino CLI | https://arduino.github.io/arduino-cli/ |
| Ядро Arduino-ESP32 | https://docs.espressif.com/projects/arduino-esp32/en/latest/ |
| ESP-IDF | https://docs.espressif.com/projects/esp-idf/en/stable/ |
| Безопасность ESP-IDF | https://docs.espressif.com/projects/esp-idf/en/stable/esp32/security/security.html |
| Бюллетени Espressif | https://www.espressif.com/en/support/documents/advisories |
| Ядро Arduino-ESP8266 | https://arduino-esp8266.readthedocs.io/ |
| PlatformIO | https://docs.platformio.org/ |
| Реестр библиотек PlatformIO | https://registry.platformio.org/ |
| Arduino Library Manager | https://docs.arduino.cc/libraries/ |
| RP2040 и Pico | https://www.raspberrypi.com/documentation/microcontrollers/ |
| STM32 | https://www.st.com/ |
| Home Assistant | https://www.home-assistant.io/docs/ |
| Уязвимости библиотек и ядер | https://github.com/advisories |
| База уязвимостей | https://nvd.nist.gov/ |
| Идентификаторы CVE | https://www.cve.org/ |

Для конкретных датчиков и модулей первоисточник — даташит производителя и документация модуля: распиновка, питание, логические уровни, временные диаграммы и допустимые режимы.

## Правила работы с источниками

- Указывай ссылку и дату проверки, если утверждение может измениться со временем.
- При расхождении документации и примера отдавай приоритет официальной документации и даташиту; фиксируй расхождение в отчёте.
- Проверяй названия функций, библиотек, топиков и параметров по документации, а не по догадке. Если функции нет в твоей версии ядра — ищи замену в руководстве по миграции.
- Не утверждай, что уязвимость затрагивает устройство, пока не сопоставил версию компонента и условия эксплуатации с бюллетенем.
- Не выдумывай модели плат, датчиков и библиотек: если не удалось подтвердить существование, скажи об этом прямо.
