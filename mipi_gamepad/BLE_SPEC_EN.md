# MIPI Robot Protocol (Quick English Spec)

This is a short firmware-facing spec for the `mipi_gamepad` app.

## BLE (Robot = Peripheral, App = Central)

**Service (16-bit):** `0x00FF`  
**Base UUID:** `000000FF-0000-1000-8000-00805F9B34FB`

**Data types**
- `float32`: 4 bytes, IEEE754, little-endian
- `float32[n]`: N * 4 bytes, little-endian
- `uint8`: 1 byte

### BLE Characteristics

| Purpose | UUID (16-bit) | Properties | Type | Notes |
|---|---:|---|---|---|
| PID Group 1 | 0xFF01 | Read/Write | float32[3] | [Kp, Ki, Kd] (BLE only tuning) |
| PID Group 2 | 0xFF02 | Read/Write | float32[3] | [Kp, Ki, Kd] |
| PID Group 3 | 0xFF03 | Read/Write | float32[3] | [Kp, Ki, Kd] |
| PID Group 4 | 0xFF04 | Read/Write | float32[3] | [Kp, Ki, Kd] |
| Throttle (Left) | 0xFF05 | Write | float32 | normalized ~[-1.0..1.0] |
| Turn (Right) | 0xFF06 | Write | float32 | normalized ~[-1.0..1.0] |
| Left Joystick | 0xFF0A | Write | float32[2] | [x,y], each ~[-1.0..1.0] |
| Right Joystick | 0xFF0B | Write | float32[2] | [x,y], each ~[-1.0..1.0] |
| Fallen Status | 0xFF0C | Read/Notify | uint8 | 0/1 |
| IsRunning | 0xFF0D | Read/Write/Notify* | uint8 | 0/1 (app subscribes if notify supported) |
| Action | 0xFF0E | Write | uint8 | see Action codes below |

**Action codes (uint8)**

| Code | Action |
|---:|---|
| 0 | Dance |
| 1 | Sleep |
| 2 | StandUp |
| 3 | SitDown |
| 4 | Wave |

> PID tuning is supported by the app **only in BLE mode** (0xFF01..0xFF04). The app does not provide PID tuning commands in Classic mode.

## Bluetooth Classic (RFCOMM / Serial)

**Transport:** Bluetooth Classic RFCOMM (SPP/Serial). The app writes to `BluetoothConnection.output`.

**Line-based framing:** every command is terminated with `\n`.

### Classic Commands

| Type | Format | Example | Meaning |
|---|---|---|---|
| Toggle (boolean) | 1 char; Upper=ON, lower=OFF | `M\n` / `m\n` | Motor enable |
| Toggle (boolean) | 1 char; Upper=ON, lower=OFF | `V\n` / `v\n` | Voice enable |
| Toggle (boolean) | 1 char; Upper=true, lower=false | `P\n` / `p\n` | Stand / Sit |
| One-shot | 1 uppercase char | `D\n` | Dance |
| Analog | `Cddd\n` (C=channel, ddd=000..200) | `T128\n` | Analog channel value |

### Analog encoding

| Item | Rule |
|---|---|
| Encode | `raw = round(normalized * 100)` clamped to [-100..100]; `ddd = raw + 100` padded to 3 digits |
| Decode | `raw = int(ddd) - 100`; `normalized = raw / 100.0` |

### Analog channel map

| Channel | Meaning |
|---|---|
| T | Throttle |
| R | Turn |
| X | Left joystick X |
| Y | Left joystick Y |
| Z | Right joystick X |
| W | Right joystick Y |
