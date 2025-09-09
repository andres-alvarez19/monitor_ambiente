/***** Processing: Visualización, promedio y control de OLED/LEDs en Arduino *****/
import processing.serial.*;

Serial arduino;
final int BAUD = 115200;
// Selección rápida del puerto: 0 = primer puerto; mira la consola para ver la lista.
int PORT_INDEX = 0;

// Rangos “saludables”
final float T_MIN = 18.0;
final float T_MAX = 26.0;
final float RH_MIN = 30.0;
final float RH_MAX = 60.0;

boolean haveData = false;
int lastSendMs = 0;

// Últimas lecturas
float bmeT = Float.NaN, bmeRH = Float.NaN, press = Float.NaN, alt = Float.NaN;
float dhtT = Float.NaN, dhtRH = Float.NaN, hi = Float.NaN;

PFont font;

void setup() {
  size(640, 360);
  background(255);

  println("Puertos serie disponibles:");
  String[] ports = Serial.list();
  for (int i = 0; i < ports.length; i++) {
    println("[" + i + "]: " + ports[i]);
  }
  if (ports.length == 0) {
    println("No hay puertos serie disponibles. Conecta el Arduino y reinicia.");
    exit();
  }

  // Ajusta PORT_INDEX si fuese necesario
  arduino = new Serial(this, Serial.list()[PORT_INDEX], BAUD);
  arduino.clear();
  arduino.bufferUntil('\n');

  font = createFont("SansSerif", 16);
  textFont(font);

  delay(700);
  sendCmd("LCDCLR");

}

void draw() {
  background(250);
  fill(20);

  // Promedios (si ambos disponibles)
  float tAvg = avg(bmeT, dhtT);
  float rhAvg = avg(bmeRH, dhtRH);
  boolean tOk = within(tAvg, T_MIN, T_MAX);
  boolean rhOk = within(rhAvg, RH_MIN, RH_MAX);
  boolean favorable = tOk && rhOk;

  // Encabezado
  textSize(18);
  text("Monitor Ambiente (Arduino + Processing)", 20, 30);

  textSize(14);
  int y = 70;

  // Mostrar lecturas crudas y promedios
  text("BME280  -> T: " + fmt(bmeT) + " °C   HR: " + fmt(bmeRH) + " %   P: " + fmt(press) + " hPa   Alt: " + fmt(alt) + " m", 20, y); y += 24;
  text("DHT11   -> T: " + fmt(dhtT) + " °C   HR: " + fmt(dhtRH) + " %   HI: " + fmt(hi) + " °C", 20, y); y += 24;

  text("Promedio Temperatura: " + fmt(tAvg) + " °C  " + (tOk ? "(OK)" : "(FUERA DE RANGO)"), 20, y); y += 24;
  text("Promedio Humedad:     " + fmt(rhAvg) + " %   " + (rhOk ? "(OK)" : "(FUERA DE RANGO)"), 20, y); y += 24;

  textSize(16);
  fill(favorable ? color(0, 150, 0) : color(180, 0, 0));
  text("Ambiente " + (favorable ? "FAVORABLE" : "NO FAVORABLE"), 20, y); y += 28;

  // Enviar al Arduino (OLED + LED) cada ~1000 ms, solo si ya recibimos datos
  if (haveData && (millis() - lastSendMs) > 1000) {
    String l1 = "T:" + shortNum(tAvg) + "C H:" + shortNum(rhAvg) + "%";
    String l2 = "Alt:" + shortNum(alt) + "m P:" + shortNum(press);
    sendCmd("LCD " + l1 + "|" + l2);
    sendCmd("LED " + (favorable ? "GREEN" : "RED"));
    lastSendMs = millis();
  }

}

void serialEvent(Serial p) {
  String line = p.readStringUntil('\n');
  if (line == null) return;
  line = line.trim();
  if (line.length() == 0) return;

  // Ejemplo de línea:
  // BME_T=24.12;BME_RH=41.55;PRESS=1017.34;ALT=-3.21;DHT_T=24.00;DHT_RH=43.00;HI=24.12
  String[] parts = split(line, ';');
  for (String kv : parts) {
    String[] pair = split(kv, '=');
    if (pair.length != 2) continue;
    String k = pair[0].trim();
    String v = pair[1].trim();
    try {
      float val = Float.parseFloat(v);
      if (k.equals("BME_T"))   bmeT = val;
      else if (k.equals("BME_RH")) bmeRH = val;
      else if (k.equals("PRESS"))  press = val;
      else if (k.equals("ALT"))    alt = val;
      else if (k.equals("DHT_T"))  dhtT = val;
      else if (k.equals("DHT_RH")) dhtRH = val;
      else if (k.equals("HI"))     hi = val;
    } catch (Exception e) {
      // Ignorar parseos fallidos
    }
    haveData = true;
  }

  // Imprime duplicados y promedios en la consola de Processing
  float tAvg = avg(bmeT, dhtT);
  float rhAvg = avg(bmeRH, dhtRH);
  println("[Lecturas] BME_T=" + fmt(bmeT) + "C, DHT_T=" + fmt(dhtT) + "C, T_avg=" + fmt(tAvg) +
          " | BME_RH=" + fmt(bmeRH) + "%, DHT_RH=" + fmt(dhtRH) + "%, RH_avg=" + fmt(rhAvg));
}

// ---------- Utilidades ----------
void sendCmd(String s) {
  if (arduino != null) {
    arduino.write(s + "\n");
  }
}

boolean within(float v, float lo, float hi) {
  return !Float.isNaN(v) && v >= lo && v <= hi;
}

float avg(float a, float b) {
  if (Float.isNaN(a)) return b;
  if (Float.isNaN(b)) return a;
  return (a + b) / 2.0;
}

String fmt(float v) {
  return Float.isNaN(v) ? "--" : nf(v, 0, 2);
}

String shortNum(float v) {
  if (Float.isNaN(v)) return "--";
  if (abs(v) >= 1000) return str(round(v));
  return nf(v, 0, 1);
}
