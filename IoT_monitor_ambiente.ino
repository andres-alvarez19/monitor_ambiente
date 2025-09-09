#include <Wire.h>
#include <Adafruit_Sensor.h>
#include <Adafruit_BME280.h>
#include <DHT.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>

// --- Config ---
#define DHTPIN    2
#define DHTTYPE   DHT11
#define LED_ROJO  12
#define LED_VERDE 13

#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 32       // <-- OLED angosto (3x1 cm): 128x32
#define OLED_ADDR 0x3C

#define SEALEVELPRESSURE_HPA 1013.25
#define SERIAL_BAUD 115200
#define SAMPLE_MS  2000

// --- Objetos ---
Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, -1);
Adafruit_BME280 bme;
DHT dht(DHTPIN, DHTTYPE);

// --- Serie / buffers ---
static char inbuf[160];
static uint8_t inidx = 0;

// --- Utils ---
void setLedState(bool favorable) {
  digitalWrite(LED_VERDE, favorable ? HIGH : LOW);
  digitalWrite(LED_ROJO,  favorable ? LOW  : HIGH);
}

void oledPrintTwoLines(const char* l1, const char* l2) {
  // Truncar a algo razonable para 128x32 (2 líneas de texto grande o 3 de tamaño 1)
  display.clearDisplay();
  display.setTextColor(SSD1306_WHITE);

  // Con 32 px de alto, usar tamaño 1 (8 px de alto) y 2 líneas separadas
  display.setTextSize(1);
  display.setCursor(0, 0);
  display.print(l1);

  display.setCursor(0, 16);
  display.print(l2);

  display.display();
}

void processCommand(char* line) {
  // Quitar CR/LF residuales
  for (char* p = line; *p; ++p) {
    if (*p == '\r' || *p == '\n') *p = '\0';
  }

  if (strncmp(line, "LED ", 4) == 0) {
    if (strstr(line + 4, "GREEN")) {
      setLedState(true);
      Serial.println("ACK:LED=GREEN");
    } else if (strstr(line + 4, "RED")) {
      setLedState(false);
      Serial.println("ACK:LED=RED");
    }
    return;
  }

  if (strncmp(line, "LCDCLR", 6) == 0) {
    display.clearDisplay();
    display.display();
    Serial.println("ACK:LCDCLR");
    return;
  }

  if (strncmp(line, "LCD ", 4) == 0) {
    char* payload = line + 4;
    // Separar en l1 | l2
    char* sep = strchr(payload, '|');
    if (sep) *sep = '\0';

    const char* l1 = payload;
    const char* l2 = sep ? (sep + 1) : "";

    oledPrintTwoLines(l1, l2);
    Serial.print("ACK:LCD l1='"); Serial.print(l1);
    Serial.print("' l2='");        Serial.print(l2);
    Serial.println("'");
    return;
  }
}

void publishReadings() {
  float bmeT   = bme.readTemperature();
  float bmeRH  = bme.readHumidity();
  float press  = bme.readPressure() / 100.0F;
  float alt    = bme.readAltitude(SEALEVELPRESSURE_HPA);

  float dhtRH  = dht.readHumidity();
  float dhtT   = dht.readTemperature();
  float dhtF   = dht.readTemperature(true);
  float hiC    = NAN;
  if (!isnan(dhtRH) && !isnan(dhtT) && !isnan(dhtF)) {
    float hiF = dht.computeHeatIndex(dhtF, dhtRH);
    hiC = dht.computeHeatIndex(dhtT, dhtRH, false);
  }

  // Línea compacta para Processing
  Serial.print("BME_T=");   Serial.print(bmeT, 2);
  Serial.print(";BME_RH="); Serial.print(bmeRH, 2);
  Serial.print(";PRESS=");  Serial.print(press, 2);
  Serial.print(";ALT=");    Serial.print(alt, 2);
  Serial.print(";DHT_T=");  Serial.print(dhtT, 2);
  Serial.print(";DHT_RH="); Serial.print(dhtRH, 2);
  Serial.print(";HI=");     Serial.print(hiC, 2);
  Serial.println();
}

void setup() {
  pinMode(LED_ROJO, OUTPUT);
  pinMode(LED_VERDE, OUTPUT);
  setLedState(false); // rojo

  Serial.begin(SERIAL_BAUD);
  delay(200);

  Wire.begin();

  if (!display.begin(SSD1306_SWITCHCAPVCC, OLED_ADDR)) {
    // No uses prints excesivos aquí para ahorrar RAM si falla
    for (;;) { delay(1000); }
  }
  display.clearDisplay();
  display.setTextSize(1);
  display.setTextColor(SSD1306_WHITE);
  display.setCursor(0, 0);
  display.println(F("Inicializando..."));
  display.display();

  bool ok = bme.begin(0x77);
  if (!ok) {
    display.clearDisplay();
    display.setCursor(0, 0); display.println(F("Err BME280"));
    display.display();
    for(;;){ delay(1000); }
  }

  dht.begin();

  oledPrintTwoLines("Listo", "Esperando...");
}

void loop() {
  // 1) Emitir lecturas
  publishReadings();

  // 2) Ventana de recepción no bloqueante
  unsigned long start = millis();
  while (millis() - start < SAMPLE_MS) {
    while (Serial.available()) {
      char c = (char)Serial.read();
      if (c == '\n') {
        inbuf[inidx] = '\0';
        if (inidx > 0) processCommand(inbuf);
        inidx = 0;
      } else if (c != '\r') {
        if (inidx < sizeof(inbuf) - 1) {
          inbuf[inidx++] = c;
        } else {
          // desbordamiento: resetear buffer
          inidx = 0;
        }
      }
    }
    delay(2);
  }
}
