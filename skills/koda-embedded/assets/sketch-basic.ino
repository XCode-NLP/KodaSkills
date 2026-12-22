// Пример неблокирующего скетча: мигание светодиодом и кнопка с подавлением дребезга.
// Плата: ESP32 (для Arduino Uno замени пины и убери IRAM_ATTR).

const int LED_PIN = 2;
const int BUTTON_PIN = 4;

const unsigned long BLINK_INTERVAL = 500;
const unsigned long DEBOUNCE_MS = 30;

volatile bool buttonEvent = false;
volatile unsigned long buttonEventMs = 0;

unsigned long lastBlink = 0;
bool ledState = false;

void IRAM_ATTR onButtonChange() {
    unsigned long now = millis();
    if (now - buttonEventMs >= DEBOUNCE_MS) {
        buttonEventMs = now;
        buttonEvent = true;
    }
}

void setup() {
    Serial.begin(115200);
    pinMode(LED_PIN, OUTPUT);
    pinMode(BUTTON_PIN, INPUT_PULLUP);
    attachInterrupt(digitalPinToInterrupt(BUTTON_PIN), onButtonChange, FALLING);
    Serial.println("Start");
}

void loop() {
    unsigned long now = millis();

    if (now - lastBlink >= BLINK_INTERVAL) {
        lastBlink = now;
        ledState = !ledState;
        digitalWrite(LED_PIN, ledState ? HIGH : LOW);
    }

    if (buttonEvent) {
        buttonEvent = false;
        Serial.println("Button pressed");
    }
}
