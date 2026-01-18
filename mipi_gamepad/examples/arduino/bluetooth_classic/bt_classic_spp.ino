#include "BluetoothSerial.h"

BluetoothSerial SerialBT;

static const char *DEVICE_NAME = "MIPIRobot_BT";

void setup() {
  Serial.begin(115200);

  if (!SerialBT.begin(DEVICE_NAME)) {
    Serial.println("BluetoothSerial start failed");
    while (true) { delay(1000); }
  }

  Serial.println("Bluetooth Classic SPP started");
  Serial.print("Device name: ");
  Serial.println(DEVICE_NAME);
}

void loop() {
  if (SerialBT.available()) {
    String incoming = SerialBT.readStringUntil('\n');
    if (incoming.length() > 0) {
      Serial.print("RX: ");
      Serial.println(incoming);
      // Echo back
      SerialBT.print("OK: ");
      SerialBT.println(incoming);
    }
  }

  if (Serial.available()) {
    String fromUsb = Serial.readStringUntil('\n');
    if (fromUsb.length() > 0) {
      SerialBT.println(fromUsb);
    }
  }
}
