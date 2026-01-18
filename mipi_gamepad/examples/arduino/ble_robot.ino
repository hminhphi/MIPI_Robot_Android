#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>

// --- UUID Definitions (16-bit) ---
#define ROBOT_SVC_UUID              0x00FF

#define CHR_PID1_UUID               0xFF01 // R/W: float[3] {kp, ki, kd}
#define CHR_PID2_UUID               0xFF02 // R/W: float[3]
#define CHR_PID3_UUID               0xFF03 // R/W: float[3]

#define CHR_LEFT_THROTTLE_UUID      0xFF05 // R/W: float
#define CHR_RIGHT_THROTTLE_UUID     0xFF06 // R/W: float
#define CHR_LEFT_JOY_UUID           0xFF0A // R/W: float[2] {x, y}
#define CHR_RIGHT_JOY_UUID          0xFF0B // R/W: float[2] {x, y}

#define CHR_FALLEN_UUID             0xFF0C // Notify/Read: uint8_t
#define CHR_IS_RUNNING_UUID         0xFF0D // R/W/Notify: uint8_t
#define CHR_ACTION_UUID             0xFF0E // Write: uint8_t

typedef struct {
  float kp;
  float ki;
  float kd;
} pid_param_t;

static pid_param_t s_pid[4];
static float s_left_throttle = 0.0f;
static float s_right_throttle = 0.0f;
static float s_left_joy[2] = {0.0f, 0.0f};
static float s_right_joy[2] = {0.0f, 0.0f};
static uint8_t s_fallen_status = 0;
static uint8_t s_is_running = 0;

BLEServer *pServer = nullptr;
BLECharacteristic *pFallenChar = nullptr;
BLECharacteristic *pIsRunningChar = nullptr;
bool deviceConnected = false;

class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer *pServer) override {
    deviceConnected = true;
    Serial.println("CONNECT");
  }

  void onDisconnect(BLEServer *pServer) override {
    deviceConnected = false;
    Serial.println("DISCONNECT");
  }
};

class RWFloatCallback : public BLECharacteristicCallbacks {
public:
  RWFloatCallback(const char *name, float *value) : _name(name), _value(value) {}

  void onRead(BLECharacteristic *c) override {
    c->setValue((uint8_t *)_value, sizeof(float));
    Serial.printf("READ %s: %.4f\n", _name, *_value);
  }

  void onWrite(BLECharacteristic *c) override {
    const uint8_t *data = c->getData();
    size_t len = c->getLength();
    if (len == sizeof(float)) {
      memcpy(_value, data, sizeof(float));
    } else if (len == sizeof(double)) {
      double tmp = 0.0;
      memcpy(&tmp, data, sizeof(double));
      *_value = (float)tmp;
    } else {
      Serial.printf("WRITE %s invalid len=%d\n", _name, (int)len);
      return;
    }
    Serial.printf("WRITE %s: %.4f\n", _name, *_value);
  }

private:
  const char *_name;
  float *_value;
};

class RWFloat2Callback : public BLECharacteristicCallbacks {
public:
  RWFloat2Callback(const char *name, float *value2) : _name(name), _value2(value2) {}

  void onRead(BLECharacteristic *c) override {
    c->setValue((uint8_t *)_value2, sizeof(float) * 2);
    Serial.printf("READ %s: %.4f, %.4f\n", _name, _value2[0], _value2[1]);
  }

  void onWrite(BLECharacteristic *c) override {
    const uint8_t *data = c->getData();
    size_t len = c->getLength();
    if (len == sizeof(float) * 2) {
      memcpy(_value2, data, sizeof(float) * 2);
    } else if (len == sizeof(double) * 2) {
      double tmp[2] = {0.0, 0.0};
      memcpy(tmp, data, sizeof(double) * 2);
      _value2[0] = (float)tmp[0];
      _value2[1] = (float)tmp[1];
    } else {
      Serial.printf("WRITE %s invalid len=%d\n", _name, (int)len);
      return;
    }
    Serial.printf("WRITE %s: %.4f, %.4f\n", _name, _value2[0], _value2[1]);
  }

private:
  const char *_name;
  float *_value2;
};

class RWU8Callback : public BLECharacteristicCallbacks {
public:
  RWU8Callback(const char *name, uint8_t *value) : _name(name), _value(value) {}

  void onRead(BLECharacteristic *c) override {
    c->setValue(_value, 1);
    Serial.printf("READ %s: %u\n", _name, *_value);
  }

  void onWrite(BLECharacteristic *c) override {
    const uint8_t *data = c->getData();
    size_t len = c->getLength();
    if (len != sizeof(uint8_t)) {
      Serial.printf("WRITE %s invalid len=%d\n", _name, (int)len);
      return;
    }
    *_value = data[0];
    c->setValue(_value, 1);
    // if (deviceConnected && c->canNotify()) {
      c->notify();
    // }
    Serial.printf("WRITE %s: %u\n", _name, *_value);
  }

private:
  const char *_name;
  uint8_t *_value;
};

class PidCallback : public BLECharacteristicCallbacks {
public:
  PidCallback(int index) : _index(index) {}

  void onRead(BLECharacteristic *c) override {
    c->setValue((uint8_t *)&s_pid[_index], sizeof(pid_param_t));
    Serial.printf("READ PID%d\n", _index + 1);
  }

  void onWrite(BLECharacteristic *c) override {
    const uint8_t *data = c->getData();
    size_t len = c->getLength();
    if (len != sizeof(pid_param_t)) {
      Serial.printf("WRITE PID%d invalid len=%d\n", _index + 1, (int)len);
      return;
    }
    memcpy(&s_pid[_index], data, sizeof(pid_param_t));
    Serial.printf("WRITE PID%d: P=%.4f I=%.4f D=%.4f\n",
                  _index + 1, s_pid[_index].kp, s_pid[_index].ki, s_pid[_index].kd);
  }

private:
  int _index;
};

class ActionCallback : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    const uint8_t *data = c->getData();
    size_t len = c->getLength();
    if (len != sizeof(uint8_t)) {
      Serial.printf("WRITE ACTION invalid len=%d\n", (int)len);
      return;
    }
    uint8_t action = data[0];
    switch (action) {
      case 0:
        Serial.println("WRITE ACTION: DANCE");
        break;
      case 2:
        Serial.println("WRITE ACTION: STAND_UP");
        break;
      case 3:
        Serial.println("WRITE ACTION: SIT_DOWN");
        break;
      default:
        Serial.printf("WRITE ACTION: %u\n", action);
        break;
    }
  }
};

static BLECharacteristic *addPidChar(BLEService *svc, uint16_t uuid, int idx) {
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID((uint16_t)uuid),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE);
  c->setCallbacks(new PidCallback(idx));
  return c;
}

static BLECharacteristic *addRWFloat(BLEService *svc, uint16_t uuid, const char *name, float *value) {
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID((uint16_t)uuid),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE);
  c->setCallbacks(new RWFloatCallback(name, value));
  return c;
}

static BLECharacteristic *addRWFloat2(BLEService *svc, uint16_t uuid, const char *name, float *value2) {
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID((uint16_t)uuid),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE);
  c->setCallbacks(new RWFloat2Callback(name, value2));
  return c;
}

static BLECharacteristic *addRWU8(BLEService *svc, uint16_t uuid, const char *name, uint8_t *value, bool notify) {
  auto props = BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE;
  if (notify) {
    props |= BLECharacteristic::PROPERTY_NOTIFY;
  }
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID((uint16_t)uuid), props);
  c->setCallbacks(new RWU8Callback(name, value));
  return c;
}

void setup() {
  Serial.begin(115200);
  BLEDevice::init("MIPIRobot");

  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService *svc = pServer->createService(BLEUUID((uint16_t)ROBOT_SVC_UUID));

  addPidChar(svc, CHR_PID1_UUID, 0);
  addPidChar(svc, CHR_PID2_UUID, 1);
  addPidChar(svc, CHR_PID3_UUID, 2);

  addRWFloat(svc, CHR_LEFT_THROTTLE_UUID, "LEFT_THROTTLE", &s_left_throttle);
  addRWFloat(svc, CHR_RIGHT_THROTTLE_UUID, "RIGHT_THROTTLE", &s_right_throttle);
  addRWFloat2(svc, CHR_LEFT_JOY_UUID, "LEFT_JOY", s_left_joy);
  addRWFloat2(svc, CHR_RIGHT_JOY_UUID, "RIGHT_JOY", s_right_joy);

  pFallenChar = svc->createCharacteristic(BLEUUID((uint16_t)CHR_FALLEN_UUID),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);

  pIsRunningChar = addRWU8(svc, CHR_IS_RUNNING_UUID, "IS_RUNNING", &s_is_running, true);

  BLECharacteristic *action = svc->createCharacteristic(BLEUUID((uint16_t)CHR_ACTION_UUID),
    BLECharacteristic::PROPERTY_WRITE);
  action->setCallbacks(new ActionCallback());

  svc->start();
  pServer->getAdvertising()->start();

  Serial.println("BLE advertising started: MIPIRobot");
}

void loop() {
  static uint32_t lastNotify = 0;
  // if (deviceConnected && millis() - lastNotify > 1000) {
  //   lastNotify = millis();
  //   s_fallen_status = !s_fallen_status;
  //   pFallenChar->setValue(&s_fallen_status, 1);
  //   pFallenChar->notify();
  //   Serial.printf("NOTIFY FALLEN: %u\n", s_fallen_status);
  // }

  if (!deviceConnected) {
    delay(50);
  }
}
