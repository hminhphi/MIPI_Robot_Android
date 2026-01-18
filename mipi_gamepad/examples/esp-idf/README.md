# ESP-IDF BLE Example (NimBLE)

Minimal BLE GATT server for the app's UUIDs. Logs every read/write/notify.

## Build

```bash
idf.py set-target esp32
idf.py menuconfig
idf.py build flash monitor
```

> Uses NimBLE (default in IDF 4.4+/5.x). Ensure Bluetooth is enabled in menuconfig if needed.
