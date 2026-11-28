# MIPI Robot Protocol (BLE + Classic)

Tài liệu ngắn gọn cho firmware/robot implement theo app `mipi_gamepad`.

## 1) BLE (ESP/Robot = Peripheral, App = Central)

**Service UUID (16-bit)**: `0x00FF`  
**Base UUID**: `000000FF-0000-1000-8000-00805F9B34FB`

### 1.1 Data types

**float32**
- 4 bytes, IEEE754 float, **little-endian**.

**float32 array**
- N * 4 bytes, lần lượt từng float32, **little-endian**.

**uint8**
- 1 byte.

### 1.2 Characteristics (theo code hiện tại)

**PID groups** (Read/Write)
- `0xFF01`, `0xFF02`, `0xFF03`, `0xFF04`: `float32[3]` = `[Kp, Ki, Kd]`

**PID tuning note**: App chỉ hỗ trợ PID tuning khi **đang ở BLE mode**. Classic mode **không có** command PID tuning từ app.

**Analog controls (normalized)**
- `0xFF05` (LeftThrottle): `float32` trong khoảng ~`[-1.0 .. 1.0]`
- `0xFF06` (RightThrottle/Turn): `float32` trong khoảng ~`[-1.0 .. 1.0]`
- `0xFF0A` (LeftJoy): `float32[2]` = `[x, y]`, mỗi giá trị ~`[-1.0 .. 1.0]`
- `0xFF0B` (RightJoy): `float32[2]` = `[x, y]`, mỗi giá trị ~`[-1.0 .. 1.0]`

**Status / state**
- `0xFF0C` (FallenStatus): `uint8` (0/1). Nên hỗ trợ `Notify` nếu có.
- `0xFF0D` (IsRunning): `uint8` (0/1). App sẽ **read** và **subscribe notify** nếu characteristic có `Notify`.

**Actions** (Write)
- `0xFF0E` (Action): `uint8`
	- `0`: Dance
	- `1`: Sleep
	- `2`: StandUp
	- `3`: SitDown
	- `4`: Wave

Ghi chú:
- App có thể dùng write without response khi phù hợp.
- Với `IsRunning`, app cũng “tự set UI state” khi bấm nút, nhưng nếu robot có notify thì UI sẽ sync theo notify.

## 2) Bluetooth Classic (RFCOMM/Serial)

Trong mode Classic, app **chỉ gửi**, không dựa vào telemetry để cập nhật trạng thái robot.

**Transport**: Bluetooth Classic RFCOMM (SPP/Serial). App gửi bytes qua `BluetoothConnection.output` (stream), nên firmware phải parse theo **stream** (packet có thể dính liền nhau).

**Terminator**: App sẽ tự động thêm `\n` sau **mỗi command** (line-based). Ví dụ: `T128\n`.

### 2.1 Frame format

App gửi chuỗi ASCII **không bắt buộc có `\n`**.

**Toggle/Boolean**: 1 ký tự, **hoa = ON**, **thường = OFF**
- `M` / `m`: Motor enable (On/Off)
- `V` / `v`: Voice enable (On/Off)
- `P` / `p`: Pose toggle (Stand=true / Sit=false)

**One-shot command**: 1 ký tự hoa
- `D`: Dance

**Analog**: 4 ký tự = `Cddd`
- `C` = 1 ký tự **hoa** (kênh)
- `ddd` = 3 chữ số `000..200`
- Decode:
	- `raw = int(ddd) - 100`  (raw trong `[-100..100]`)
	- `normalized = raw / 100.0`

Mapping analog channels:
- `Tddd`: Throttle
- `Rddd`: Turn
- `Xddd`: Left joystick X
- `Yddd`: Left joystick Y
- `Zddd`: Right joystick X
- `Wddd`: Right joystick Y

Ghi chú:
- App chỉ gửi analog khi đang running (đã bật `M`). Khi stop, app sẽ gửi về trung tính (100) rồi gửi `m`.

## 3) PID tuning (đề xuất)

App hiện tại chỉ hỗ trợ PID tuning qua **BLE** bằng các characteristic `0xFF01..0xFF04` (float32[3]).

Nếu firmware muốn mở rộng PID tuning qua Classic, có thể tự định nghĩa thêm (không thuộc scope app hiện tại).
