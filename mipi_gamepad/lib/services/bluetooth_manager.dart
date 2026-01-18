import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as ble;
import 'package:flutter_bluetooth_serial_plus/flutter_bluetooth_serial_plus.dart' as classic;

enum BluetoothMode { none, ble, classic }
enum AppConnectionState { disconnected, scanning, connecting, connected }

class BleUuids {
  static const service = '00ff';
  static const pidGroups = [
    'ff01',
    'ff02',
    'ff03',
    'ff04',
  ]; // each represents a PID group
  static const leftThrottle = 'ff05';
  static const rightThrottle = 'ff06';
  static const leftJoy = 'ff0a';
  static const rightJoy = 'ff0b';
  static const fallenStatus = 'ff0c';
  static const isRunning = 'ff0d';
  static const action = 'ff0e';
}

class RobotActionCodes {
  static const int dance = 0;
  static const int sleep = 1;
  static const int standUp = 2;
  static const int sitDown = 3;
  static const int wave = 4;
}

class BluetoothManager extends ChangeNotifier {
  BluetoothMode _mode = BluetoothMode.none;
  AppConnectionState _connectionState = AppConnectionState.disconnected;
  
  // BLE
  ble.BluetoothDevice? _bleDevice;
  ble.BluetoothCharacteristic? _writeCharacteristic;
  final Map<String, ble.BluetoothCharacteristic> _bleCharacteristics = {};
  List<ble.ScanResult> _bleScanResults = [];
  StreamSubscription? _bleScanSubscription;
  StreamSubscription<bool>? _bleIsScanningSubscription;
  StreamSubscription? _bleConnectionSubscription;
  StreamSubscription? _isRunningSubscription;

  // Robot state
  bool _isRunning = false;

  // Classic
  classic.BluetoothConnection? _classicConnection;
  final List<classic.BluetoothDiscoveryResult> _classicScanResults = [];
  StreamSubscription? _classicScanSubscription;
  StreamSubscription? _classicInputSubscription;

  // Getters
  BluetoothMode get mode => _mode;
  AppConnectionState get connectionState => _connectionState;
  List<ble.ScanResult> get bleScanResults => _bleScanResults;
  List<classic.BluetoothDiscoveryResult> get classicScanResults => _classicScanResults;
  bool get isConnected => _connectionState == AppConnectionState.connected;
  bool get isRunning => _isRunning;
  String? get connectedDeviceName {
    if (_mode == BluetoothMode.ble) return _bleDevice?.platformName;
    if (_mode == BluetoothMode.classic) return _classicConnection?.isConnected == true ? "Classic Device" : null; // Classic connection doesn't easily store name after connect unless we save it
    return null;
  }

  Future<void> setMode(BluetoothMode mode) async {
    await disconnect();
    _mode = mode;
    notifyListeners();
  }

  static const String _btBaseUuidSuffix = '-0000-1000-8000-00805f9b34fb';

  String? _tryExtract16BitUuid(String fullLower) {
    // Common BLE base UUID format: 0000xxxx-0000-1000-8000-00805f9b34fb
    if (fullLower.length == 36 && fullLower.endsWith(_btBaseUuidSuffix) && fullLower.startsWith('0000')) {
      return fullLower.substring(4, 8);
    }
    return null;
  }

  ble.BluetoothCharacteristic? _getBleCharacteristic(String uuid) {
    final key = uuid.toLowerCase();
    final direct = _bleCharacteristics[key];
    if (direct != null) return direct;

    if (key.length == 4) {
      final expanded = '0000$key$_btBaseUuidSuffix';
      return _bleCharacteristics[expanded];
    }

    final short = _tryExtract16BitUuid(key);
    if (short != null) {
      return _bleCharacteristics[short] ?? _bleCharacteristics[key];
    }
    return null;
  }

  Future<void> startScan() async {
    if (_connectionState == AppConnectionState.scanning) return;

    // Avoid accumulating duplicate scan subscriptions.
    await _bleScanSubscription?.cancel();
    _bleScanSubscription = null;
    await _bleIsScanningSubscription?.cancel();
    _bleIsScanningSubscription = null;
    await _classicScanSubscription?.cancel();
    _classicScanSubscription = null;

    _connectionState = AppConnectionState.scanning;
    notifyListeners();

    if (_mode == BluetoothMode.ble) {
      _bleScanResults.clear();
      try {
        // Start scanning
        await ble.FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
        
        _bleScanSubscription = ble.FlutterBluePlus.scanResults.listen((results) {
          _bleScanResults = results;
          notifyListeners();
        });

        // Listen for scan stop
        _bleIsScanningSubscription = ble.FlutterBluePlus.isScanning.listen((isScanning) {
          if (!isScanning && _connectionState == AppConnectionState.scanning) {
             _connectionState = AppConnectionState.disconnected;
             notifyListeners();
          }
        });

      } catch (e) {
        debugPrint("BLE Scan Error: $e");
        _connectionState = AppConnectionState.disconnected;
        notifyListeners();
      }
    } else if (_mode == BluetoothMode.classic) {
      _classicScanResults.clear();
      try {
        _classicScanSubscription = classic.FlutterBluetoothSerial.instance.startDiscovery().listen((r) {
          final existingIndex = _classicScanResults.indexWhere((element) => element.device.address == r.device.address);
          if (existingIndex >= 0) {
            _classicScanResults[existingIndex] = r;
          } else {
            _classicScanResults.add(r);
          }
          notifyListeners();
        });
        
        _classicScanSubscription?.onDone(() {
           if(_connectionState == AppConnectionState.scanning) {
             _connectionState = AppConnectionState.disconnected;
             notifyListeners();
           }
        });
      } catch (e) {
         debugPrint("Classic Scan Error: $e");
         _connectionState = AppConnectionState.disconnected;
         notifyListeners();
      }
    }
  }

  Future<void> stopScan() async {
    // Stop both types defensively; mode may change while disconnecting.
    try {
      await ble.FlutterBluePlus.stopScan();
    } catch (_) {}
    await _bleScanSubscription?.cancel();
    _bleScanSubscription = null;
    await _bleIsScanningSubscription?.cancel();
    _bleIsScanningSubscription = null;

    try {
      await classic.FlutterBluetoothSerial.instance.cancelDiscovery();
    } catch (_) {}
    await _classicScanSubscription?.cancel();
    _classicScanSubscription = null;

    if (_connectionState == AppConnectionState.scanning) {
      _connectionState = AppConnectionState.disconnected;
      notifyListeners();
    }
  }

  Future<void> connectBLE(ble.BluetoothDevice device) async {
    await stopScan();
    _connectionState = AppConnectionState.connecting;
    notifyListeners();

    try {
      await device.connect();
      _bleDevice = device;
      _bleCharacteristics.clear();
      
      // Discover services
      List<ble.BluetoothService> services = await device.discoverServices();
      debugPrint('Discovered ${services.length} services:');
      for (var service in services) {
        debugPrint('Service: ${service.uuid}');
        for (var characteristic in service.characteristics) {
          final charUuid = characteristic.uuid.toString().toLowerCase();
          debugPrint('  Char: $charUuid in service ${service.uuid}, read: ${characteristic.properties.read}, write: ${characteristic.properties.write}, writeNoResp: ${characteristic.properties.writeWithoutResponse}');
        }
      }
      for (var service in services) {
        for (var characteristic in service.characteristics) {
          final charUuid = characteristic.uuid.toString().toLowerCase();
          if (_writeCharacteristic == null && (characteristic.properties.write || characteristic.properties.writeWithoutResponse)) {
            _writeCharacteristic = characteristic;
          }
          _bleCharacteristics[charUuid] = characteristic;
          final short = _tryExtract16BitUuid(charUuid);
          if (short != null) {
            _bleCharacteristics[short] = characteristic;
          }
        }
      }
      
      _bleConnectionSubscription = device.connectionState.listen((state) {
        if (state == ble.BluetoothConnectionState.disconnected) {
          disconnect();
        }
      });

      // Subscribe to isRunning notifications
      await _subscribeToIsRunning();

      _connectionState = AppConnectionState.connected;
      notifyListeners();
    } catch (e) {
      debugPrint("BLE Connect Error: $e");
      disconnect();
    }
  }

  Future<void> connectClassic(classic.BluetoothDevice device) async {
    await stopScan();
    _connectionState = AppConnectionState.connecting;
    notifyListeners();
    
    try {
      _classicConnection = await classic.BluetoothConnection.toAddress(device.address);
      _connectionState = AppConnectionState.connected;
      
      // Listen for disconnection
      _classicInputSubscription?.cancel();
      _classicInputSubscription = null;
      final input = _classicConnection?.input;
      if (input != null) {
        _classicInputSubscription = input.listen(
          (_) {},
          onDone: () {
            disconnect();
          },
          onError: (_) {
            disconnect();
          },
          cancelOnError: true,
        );
      } else {
        debugPrint('Classic input stream is null; cannot listen for disconnect.');
      }
      
      notifyListeners();
    } catch (e) {
      debugPrint("Classic Connect Error: $e");
      disconnect();
    }
  }

  Future<void> disconnect() async {
    await stopScan();
    _isRunningSubscription?.cancel();
    _isRunningSubscription = null;
    _updateRunningState(false, notify: false);
    if (_mode == BluetoothMode.ble) {
      if (_bleDevice != null) {
        await _bleDevice!.disconnect();
      }
      _bleConnectionSubscription?.cancel();
      _bleDevice = null;
      _writeCharacteristic = null;
      _bleCharacteristics.clear();
    } else if (_mode == BluetoothMode.classic) {
      _classicInputSubscription?.cancel();
      _classicInputSubscription = null;
      if (_classicConnection != null) {
        await _classicConnection!.close();
        _classicConnection = null;
      }
    }
    _connectionState = AppConnectionState.disconnected;
    notifyListeners();
  }

  Future<void> sendData(String data) async {
    if (!isConnected) return;

    try {
      if (_mode == BluetoothMode.ble && _writeCharacteristic != null) {
        await _writeCharacteristic!.write(utf8.encode(data), withoutResponse: true);
      } else if (_mode == BluetoothMode.classic && _classicConnection != null) {
        _classicConnection!.output.add(utf8.encode(data));
        await _classicConnection!.output.allSent;
      }
    } catch (e) {
      debugPrint("Send Data Error: $e");
    }
  }

  // ===== Classic (Bluetooth Serial) command helpers =====
  // Classic mode is write-only from the app's perspective.
  // - Toggle/boolean: 1 character, case indicates state (e.g. 'M'/'m').
  // - Analog: 1 uppercase character + 3 digits (000..200) encoding -100..100 via +100 offset.
  // - Joystick (classic): Jxxxyyy / Kxxxyyy (x,y each encoded like analog)

  Future<void> _sendClassicRaw(String data) async {
    if (!isConnected) return;
    if (_classicConnection == null) return;
    try {
      final framed = data.endsWith('\n') ? data : '$data\n';
      _classicConnection!.output.add(utf8.encode(framed));
      await _classicConnection!.output.allSent;
    } catch (e) {
      debugPrint("Classic Send Error: $e");
    }
  }

  Future<void> sendClassicToggle(String codeUpper, bool enabled) async {
    if (_mode != BluetoothMode.classic) return;
    if (codeUpper.isEmpty) return;
    final c = codeUpper[0];
    final payload = enabled ? c.toUpperCase() : c.toLowerCase();
    await _sendClassicRaw(payload);
  }

  Future<void> sendClassicCommand(String codeUpper) async {
    if (_mode != BluetoothMode.classic) return;
    if (codeUpper.isEmpty) return;
    await _sendClassicRaw(codeUpper[0].toUpperCase());
  }

  Future<void> sendClassicAnalog(
    String codeUpper,
    double normalized,
  ) async {
    if (_mode != BluetoothMode.classic) return;
    if (codeUpper.isEmpty) return;

    final key = codeUpper[0].toUpperCase();

    final value = (normalized * 100).round().clamp(-100, 100);
    final encoded = (value + 100).toString().padLeft(3, '0');
    final payload = '$key$encoded';
    await _sendClassicRaw(payload);
  }

  Future<void> sendClassicJoystick(
    String codeUpper,
    double x,
    double y,
  ) async {
    if (_mode != BluetoothMode.classic) return;
    if (codeUpper.isEmpty) return;

    final key = codeUpper[0].toUpperCase();

    String encode(double v) {
      final value = (v * 100).round().clamp(-100, 100);
      return (value + 100).toString().padLeft(3, '0');
    }

    final payload = '$key${encode(x)}${encode(y)}';
    await _sendClassicRaw(payload);
  }

  Future<void> updateLeftThrottle(double value) async {
    if (_mode != BluetoothMode.ble) return;
    await _writeFloat(BleUuids.leftThrottle, value);
  }

  Future<void> updateRightThrottle(double value) async {
    if (_mode != BluetoothMode.ble) return;
    await _writeFloat(BleUuids.rightThrottle, value);
  }

  Future<void> updateLeftJoy(double valueX, double valueY) async {
    if (_mode != BluetoothMode.ble) return;
    await _writeFloatArray(BleUuids.leftJoy, [valueX, valueY]);
  }

  Future<void> updateRightJoy(double valueX, double valueY) async {
    if (_mode != BluetoothMode.ble) return;
    await _writeFloatArray(BleUuids.rightJoy, [valueX, valueY]);
  }

  Future<void> updatePidGroup(int groupIndex, List<double> values) async {
    if (_mode != BluetoothMode.ble) return;
    if (groupIndex < 0 || groupIndex >= BleUuids.pidGroups.length) return;
    await _writeFloatArray(BleUuids.pidGroups[groupIndex], values.take(3).toList());
  }

  Future<List<double>?> readPidGroup(int groupIndex) async {
    if (_mode != BluetoothMode.ble) return null;
    if (!isConnected) return null;
    if (groupIndex < 0 || groupIndex >= BleUuids.pidGroups.length) return null;
    return _readFloatArray(BleUuids.pidGroups[groupIndex], 3);
  }

  Future<void> sendIsRunningCommand(bool isRunning) async {
    if (_mode == BluetoothMode.ble) {
      await _writeUint8(BleUuids.isRunning, isRunning ? 1 : 0);
    }
    _updateRunningState(isRunning);
  }

  Future<void> sendActionCommand(int code) async {
    if (_mode != BluetoothMode.ble) return;
    await _writeUint8(BleUuids.action, code);
  }

  Future<void> _subscribeToIsRunning() async {
    final characteristic = _getBleCharacteristic(BleUuids.isRunning);
    if (characteristic == null) return;

    // Read initial value
    if (characteristic.properties.read) {
      try {
        final bytes = await characteristic.read();
        if (bytes.isNotEmpty) {
          _updateRunningState(bytes[0] != 0);
        }
      } catch (e) {
        debugPrint('Read isRunning failed: $e');
      }
    }

    // Subscribe to notifications
    if (characteristic.properties.notify) {
      try {
        await characteristic.setNotifyValue(true);
        _isRunningSubscription = characteristic.onValueReceived.listen((bytes) {
          if (bytes.isNotEmpty) {
            _updateRunningState(bytes[0] != 0);
          }
        });
      } catch (e) {
        debugPrint('Subscribe isRunning failed: $e');
      }
    }
  }

  void _updateRunningState(bool newValue, {bool notify = true}) {
    if (_isRunning == newValue) return;
    _isRunning = newValue;
    if (notify) {
      notifyListeners();
    }
  }

  Future<void> _writeFloat(String uuid, double value) async {
    final data = ByteData(4)..setFloat32(0, value.toDouble(), Endian.little);
    await _writeBleCharacteristic(uuid, data.buffer.asUint8List());
  }

  Future<void> _writeFloatArray(String uuid, List<double> values) async {
    final byteData = ByteData(4 * values.length);
    for (int i = 0; i < values.length; i++) {
      byteData.setFloat32(i * 4, values[i].toDouble(), Endian.little);
    }
    await _writeBleCharacteristic(uuid, byteData.buffer.asUint8List());
  }

  Future<void> _writeUint8(String uuid, int value) async {
    final data = Uint8List.fromList([value & 0xFF]);
    await _writeBleCharacteristic(uuid, data);
  }

  Future<List<double>?> _readFloatArray(String uuid, int expectedLength) async {
    final bytes = await _readBleCharacteristic(uuid);
    if (bytes == null || bytes.length < expectedLength * 4) return null;
    final byteData = ByteData.sublistView(Uint8List.fromList(bytes));
    final result = <double>[];
    for (int i = 0; i < expectedLength; i++) {
      result.add(byteData.getFloat32(i * 4, Endian.little));
    }
    return result;
  }

  Future<List<int>?> _readBleCharacteristic(String uuid) async {
    if (!isConnected || _mode != BluetoothMode.ble) return null;
    final characteristic = _getBleCharacteristic(uuid);
    if (characteristic == null || !characteristic.properties.read) return null;
    try {
      return await characteristic.read();
    } catch (e) {
      debugPrint('Read $uuid failed: $e');
      return null;
    }
  }

  Future<void> _writeBleCharacteristic(String uuid, List<int> value) async {
    if (!isConnected || _mode != BluetoothMode.ble) return;
    final characteristic = _getBleCharacteristic(uuid);
    if (characteristic == null) return;
    final supportsWriteWithResponse = characteristic.properties.write;
    final supportsWriteWithoutResponse = characteristic.properties.writeWithoutResponse;
    bool attemptWithoutResponse = supportsWriteWithoutResponse && !supportsWriteWithResponse;
    try {
      await characteristic.write(value, withoutResponse: attemptWithoutResponse);
    } catch (e) {
      if (attemptWithoutResponse && supportsWriteWithResponse) {
        // Fallback to write with response if no-response is rejected at runtime.
        try {
          await characteristic.write(value, withoutResponse: false);
          return;
        } catch (_) {}
      }
      debugPrint('Write $uuid failed: $e');
    }
  }
}
