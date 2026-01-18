#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

// --- UUID Definitions (16-bit) ---
#define ROBOT_SVC_UUID              0x00FF

#define CHR_PID1_UUID               0xFF01 // R/W: float[3] {kp, ki, kd}
#define CHR_PID2_UUID               0xFF02 // R/W: float[3]
#define CHR_PID3_UUID               0xFF03 // R/W: float[3]
#define CHR_PID4_UUID               0xFF04 // R/W: float[3]

#define CHR_VELOCITY_UUID           0xFF05 // R/W: float
#define CHR_YAW_ANGLE_UUID          0xFF06 // R/W: float
#define CHR_PITCH_AXIS_UUID         0xFF07 // R: float
#define CHR_PITCH_OFFSET_UUID       0xFF08 // R/W: float

#define CHR_ROBOT_HEIGHT_UUID       0xFF09 // R/W: float
#define CHR_LEFT_LEG_UUID           0xFF0A // R/W: float
#define CHR_RIGHT_LEG_UUID          0xFF0B // R/W: float

#define CHR_FALLEN_UUID             0xFF0C // Notify/Read: uint8_t
#define CHR_ACTION_UUID             0xFF0D // Write: uint8_t

typedef struct {
  float kp;
  float ki;
  float kd;
} pid_param_t;

static pid_param_t s_pid[4];
static float s_velocity = 0.0f;
static float s_yaw_angle = 0.0f;
static float s_pitch_axis = 0.0f;
static float s_pitch_offset = 0.0f;
static float s_robot_height = 0.0f;
static float s_left_leg = 0.0f;
static float s_right_leg = 0.0f;
static uint8_t s_fallen_status = 0;

BLEServer *pServer = nullptr;
BLECharacteristic *pFallenChar = nullptr;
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
    std::string v = c->getValue();
    if (v.size() != sizeof(float)) {
      Serial.printf("WRITE %s invalid len=%d\n", _name, (int)v.size());
      return;
    }
    memcpy(_value, v.data(), sizeof(float));
    Serial.printf("WRITE %s: %.4f\n", _name, *_value);
  }

private:
  const char *_name;
  float *_value;
};

class RFloatCallback : public BLECharacteristicCallbacks {
public:
  RFloatCallback(const char *name, float *value) : _name(name), _value(value) {}

  void onRead(BLECharacteristic *c) override {
    c->setValue((uint8_t *)_value, sizeof(float));
    Serial.printf("READ %s: %.4f\n", _name, *_value);
  }

private:
  const char *_name;
  float *_value;
};

class PidCallback : public BLECharacteristicCallbacks {
public:
  PidCallback(int index) : _index(index) {}

  void onRead(BLECharacteristic *c) override {
    c->setValue((uint8_t *)&s_pid[_index], sizeof(pid_param_t));
    Serial.printf("READ PID%d\n", _index + 1);
  }

  void onWrite(BLECharacteristic *c) override {
    std::string v = c->getValue();
    if (v.size() != sizeof(pid_param_t)) {
      Serial.printf("WRITE PID%d invalid len=%d\n", _index + 1, (int)v.size());
      return;
    }
    memcpy(&s_pid[_index], v.data(), sizeof(pid_param_t));
    Serial.printf("WRITE PID%d: P=%.4f I=%.4f D=%.4f\n",
                  _index + 1, s_pid[_index].kp, s_pid[_index].ki, s_pid[_index].kd);
  }

private:
  int _index;
};

class ActionCallback : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    std::string v = c->getValue();
    if (v.size() != sizeof(uint8_t)) {
      Serial.printf("WRITE ACTION invalid len=%d\n", (int)v.size());
      return;
    }
    uint8_t action = v[0];
    Serial.printf("WRITE ACTION: %u\n", action);
  }
};

static BLECharacteristic *addPidChar(BLEService *svc, uint16_t uuid, int idx) {
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID(uuid),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE);
  c->setCallbacks(new PidCallback(idx));
  return c;
}

static BLECharacteristic *addRWFloat(BLEService *svc, uint16_t uuid, const char *name, float *value) {
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID(uuid),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE);
  c->setCallbacks(new RWFloatCallback(name, value));
  return c;
}

static BLECharacteristic *addRFloat(BLEService *svc, uint16_t uuid, const char *name, float *value) {
  BLECharacteristic *c = svc->createCharacteristic(BLEUUID(uuid),
    BLECharacteristic::PROPERTY_READ);
  c->setCallbacks(new RFloatCallback(name, value));
  return c;
}

void setup() {
  Serial.begin(115200);
  BLEDevice::init("MIPIRobot");

  pServer = BLEDevice::createServer();
  pServer->setCallbacks(new ServerCallbacks());

  BLEService *svc = pServer->createService(BLEUUID(ROBOT_SVC_UUID));

  addPidChar(svc, CHR_PID1_UUID, 0);
  addPidChar(svc, CHR_PID2_UUID, 1);
  addPidChar(svc, CHR_PID3_UUID, 2);
  addPidChar(svc, CHR_PID4_UUID, 3);

  addRWFloat(svc, CHR_VELOCITY_UUID, "VELOCITY", &s_velocity);
  addRWFloat(svc, CHR_YAW_ANGLE_UUID, "YAW", &s_yaw_angle);
  addRFloat(svc, CHR_PITCH_AXIS_UUID, "PITCH_AXIS", &s_pitch_axis);
  addRWFloat(svc, CHR_PITCH_OFFSET_UUID, "PITCH_OFFSET", &s_pitch_offset);

  addRWFloat(svc, CHR_ROBOT_HEIGHT_UUID, "ROBOT_HEIGHT", &s_robot_height);
  addRWFloat(svc, CHR_LEFT_LEG_UUID, "LEFT_LEG", &s_left_leg);
  addRWFloat(svc, CHR_RIGHT_LEG_UUID, "RIGHT_LEG", &s_right_leg);

  pFallenChar = svc->createCharacteristic(BLEUUID(CHR_FALLEN_UUID),
    BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  pFallenChar->addDescriptor(new BLE2902());

  BLECharacteristic *action = svc->createCharacteristic(BLEUUID(CHR_ACTION_UUID),
    BLECharacteristic::PROPERTY_WRITE);
  action->setCallbacks(new ActionCallback());

  svc->start();
  pServer->getAdvertising()->start();

  Serial.println("BLE advertising started: MIPIRobot");
}

void loop() {
  static uint32_t lastNotify = 0;
  if (deviceConnected && millis() - lastNotify > 1000) {
    lastNotify = millis();
    s_fallen_status = !s_fallen_status;
    pFallenChar->setValue(&s_fallen_status, 1);
    pFallenChar->notify();
    Serial.printf("NOTIFY FALLEN: %u\n", s_fallen_status);
  }

  if (!deviceConnected) {
    delay(50);
  }
}
