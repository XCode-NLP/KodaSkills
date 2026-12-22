// Пример подключения к Wi-Fi и MQTT с LWT и переподключением.
// Секреты передавай через NVS или локальный secrets.h, исключённый из Git.

#include <WiFi.h>
#include <PubSubClient.h>

#include "secrets.h" // WIFI_SSID, WIFI_PASS, MQTT_HOST, MQTT_USER, MQTT_PASS

const char *DEVICE_ID = "room-sensor-1";
const char *STATE_TOPIC = "home/room/sensor/state";
const char *AVAILABILITY_TOPIC = "home/room/sensor/availability";

WiFiClient net;
PubSubClient mqtt(net);

unsigned long lastAttempt = 0;
const unsigned long RETRY_INTERVAL = 5000;

bool connectMqtt() {
    return mqtt.connect(
        DEVICE_ID,
        MQTT_USER,
        MQTT_PASS,
        AVAILABILITY_TOPIC, 0, true, "offline"
    );
}

void onMessage(char *topic, byte *payload, unsigned int length) {
    // Обработка входящих команд с проверкой длины и формата.
}

void setup() {
    Serial.begin(115200);
    WiFi.mode(WIFI_STA);
    WiFi.persistent(false);
    WiFi.begin(WIFI_SSID, WIFI_PASS);

    mqtt.setServer(MQTT_HOST, 1883);
    mqtt.setCallback(onMessage);
    mqtt.setBufferSize(512);
}

void loop() {
    if (WiFi.status() == WL_CONNECTED && !mqtt.connected()) {
        unsigned long now = millis();
        if (now - lastAttempt >= RETRY_INTERVAL) {
            lastAttempt = now;
            if (connectMqtt()) {
                mqtt.publish(AVAILABILITY_TOPIC, "online", true);
                mqtt.subscribe("home/room/sensor/command", 1);
                mqtt.publish(STATE_TOPIC, "{\"ok\":true}", true);
            }
        }
    }

    if (mqtt.connected()) {
        mqtt.loop();
    }
}
