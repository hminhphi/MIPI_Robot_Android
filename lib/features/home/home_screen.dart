import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../calibration_screen/calibration_screen.dart';
import '../../services/bluetooth_manager.dart';
import '../../services/ads_service.dart';
import '../../widgets/custom_joystick.dart';
import 'widgets/bluetooth_connection_dialog.dart';
import 'widgets/code_info_dialog.dart';
import 'widgets/home_view.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  double _throttleValue = 0.0;
  double _turnValue = 0.0;
  double _leftJoystickX = 0.0;
  double _leftJoystickY = 0.0;
  double _rightJoystickX = 0.0;
  double _rightJoystickY = 0.0;
  bool _voiceCommandEnabled = false;
  bool _isStanding = true;

  late final _RateLimitedSender<double> _leftThrottleSender;
  late final _RateLimitedSender<double> _rightThrottleSender;
  late final _RateLimitedSender<(double, double)> _leftJoySender;
  late final _RateLimitedSender<(double, double)> _rightJoySender;
  late final _GlobalSendQueue _sendQueue;

  BluetoothManager? _manager;
  bool _wasConnected = false;

  @override
  void initState() {
    super.initState();

    // Provider is available (HomeScreen is under MultiProvider in main).
    _manager = context.read<BluetoothManager>();
    _wasConnected = _manager!.isConnected;
    _manager!.addListener(_onManagerChanged);

    // Global queue to prevent congestion
    _sendQueue = _GlobalSendQueue();

    Duration analogInterval() {
      final mode = _manager?.mode;
      return mode == BluetoothMode.classic
          ? const Duration(milliseconds: 200)
          : const Duration(milliseconds: 100);
    }

    bool sameAnalogDouble(double a, double b) {
      // For Classic, compare by quantized value (-100..100) to avoid sending
      // many packets that end up identical after encoding.
      if (_manager?.mode == BluetoothMode.classic) {
        return (a * 100).round().clamp(-100, 100) == (b * 100).round().clamp(-100, 100);
      }
      return a == b;
    }

    bool sameAnalogPair((double, double) a, (double, double) b) {
      if (_manager?.mode == BluetoothMode.classic) {
        final ax = (a.$1 * 100).round().clamp(-100, 100);
        final ay = (a.$2 * 100).round().clamp(-100, 100);
        final bx = (b.$1 * 100).round().clamp(-100, 100);
        final by = (b.$2 * 100).round().clamp(-100, 100);
        return ax == bx && ay == by;
      }
      return a == b;
    }

    _leftThrottleSender = _RateLimitedSender<double>(
      onSend: _sendLeftThrottle,
      minIntervalProvider: analogInterval,
      equals: sameAnalogDouble,
    );
    _rightThrottleSender = _RateLimitedSender<double>(
      onSend: _sendRightThrottle,
      minIntervalProvider: analogInterval,
      equals: sameAnalogDouble,
    );
    _leftJoySender = _RateLimitedSender<(double, double)>(
      onSend: _sendLeftJoy,
      minIntervalProvider: analogInterval,
      equals: sameAnalogPair,
    );
    _rightJoySender = _RateLimitedSender<(double, double)>(
      onSend: _sendRightJoy,
      minIntervalProvider: analogInterval,
      equals: sameAnalogPair,
    );
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _onManagerChanged() {
    final manager = _manager;
    if (manager == null) return;
    final isConnectedNow = manager.isConnected;

    // Show only on transition to connected.
    if (!_wasConnected && isConnectedNow) {
      AdsService.instance.showInterstitialIfAvailable();
    }
    _wasConnected = isConnectedNow;
  }

  @override
  void dispose() {
    _manager?.removeListener(_onManagerChanged);
    _sendQueue.dispose();
    _leftThrottleSender.dispose();
    _rightThrottleSender.dispose();
    _leftJoySender.dispose();
    _rightJoySender.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  HomeUiState _buildUiState(BluetoothManager manager) {
    return HomeUiState(
      isStarted: manager.isRunning,
      voiceCommandEnabled: _voiceCommandEnabled,
      isStanding: _isStanding,
      throttleValue: _throttleValue,
      turnValue: _turnValue,
      leftJoystickX: _leftJoystickX,
      leftJoystickY: _leftJoystickY,
      rightJoystickX: _rightJoystickX,
      rightJoystickY: _rightJoystickY,
    );
  }

  @override
  Widget build(BuildContext context) {
    final manager = context.watch<BluetoothManager>();
    return HomeView(
      state: _buildUiState(manager),
      isBluetoothConnected: manager.isConnected,
      onThrottleChanged: _onThrottleChanged,
      onTurnChanged: _onTurnChanged,
      onLeftJoystickChanged: _onLeftJoystickChanged,
      onRightJoystickChanged: _onRightJoystickChanged,
      onToggleStartStop: _toggleStartStop,
      onOpenCalibration: _openCalibration,
      onShowBluetoothDialog: _showBluetoothDialog,
      onShowCodeInfo: _showCodeInfoDialog,
      onJump: _onDancePressed,
      onVoiceToggle: _onVoiceToggle,
      onStandSitToggle: _onStandSitToggle,
    );
  }

  void _onThrottleChanged(double value) {
    _throttleValue = value;
    _leftThrottleSender.update(value);
  }

  void _onTurnChanged(double value) {
    _turnValue = value;
    _rightThrottleSender.update(value);
  }

  void _onLeftJoystickChanged(StickDragDetails details) {
    _leftJoystickX = details.x;
    _leftJoystickY = details.y;
    _leftJoySender.update((_leftJoystickX, _leftJoystickY));
  }

  void _onRightJoystickChanged(StickDragDetails details) {
    _rightJoystickX = details.x;
    _rightJoystickY = details.y;
    _rightJoySender.update((_rightJoystickX, _rightJoystickY));
  }

  void _sendLeftThrottle(double value) {
    if (!mounted) return;
    final manager = context.read<BluetoothManager>();
    _sendQueue.enqueue(() {
      if (manager.mode == BluetoothMode.ble) {
        manager.updateLeftThrottle(value);
      } else {
        manager.sendClassicAnalog('T', value);
      }
    }, channel: 'leftThrottle');
  }

  void _sendRightThrottle(double value) {
    if (!mounted) return;
    final manager = context.read<BluetoothManager>();
    _sendQueue.enqueue(() {
      if (manager.mode == BluetoothMode.ble) {
        manager.updateRightThrottle(value);
      } else {
        manager.sendClassicAnalog('R', value);
      }
    }, channel: 'rightThrottle');
  }

  void _sendLeftJoy((double, double) value) {
    if (!mounted) return;
    final manager = context.read<BluetoothManager>();
    _sendQueue.enqueue(() {
      if (manager.mode == BluetoothMode.ble) {
        manager.updateLeftJoy(value.$1, value.$2);
      } else {
        manager.sendClassicJoystick('J', value.$1, value.$2);
      }
    }, channel: 'leftJoy');
  }

  void _sendRightJoy((double, double) value) {
    if (!mounted) return;
    final manager = context.read<BluetoothManager>();
    _sendQueue.enqueue(() {
      if (manager.mode == BluetoothMode.ble) {
        manager.updateRightJoy(value.$1, value.$2);
      } else {
        manager.sendClassicJoystick('K', value.$1, value.$2);
      }
    }, channel: 'rightJoy');
  }

  void _toggleStartStop() {
    final manager = context.read<BluetoothManager>();
    final newState = !manager.isRunning;

    if (manager.mode == BluetoothMode.ble) {
      manager.sendIsRunningCommand(newState);
      if (newState) {
        _leftThrottleSender.forceSend(_throttleValue);
        _rightThrottleSender.forceSend(_turnValue);
        _leftJoySender.forceSend((_leftJoystickX, _leftJoystickY));
        _rightJoySender.forceSend((_rightJoystickX, _rightJoystickY));
      } else {
        _resetControlValues();
        _leftThrottleSender.forceSend(0);
        _rightThrottleSender.forceSend(0);
        _leftJoySender.forceSend((0.0, 0.0));
        _rightJoySender.forceSend((0.0, 0.0));
      }
      return;
    }

    // Classic (compact protocol)
    if (newState) {
      // On/Off = M/m (as requested)
      manager.sendClassicToggle('M', true);
      manager.sendIsRunningCommand(true);

      // Push current control values once
      manager.sendClassicAnalog('T', _throttleValue);
      manager.sendClassicAnalog('R', _turnValue);
      manager.sendClassicJoystick('J', _leftJoystickX, _leftJoystickY);
      manager.sendClassicJoystick('K', _rightJoystickX, _rightJoystickY);
    } else {
      // Send neutral controls then disable
      manager.sendClassicAnalog('T', 0.0);
      manager.sendClassicAnalog('R', 0.0);
      manager.sendClassicJoystick('J', 0.0, 0.0);
      manager.sendClassicJoystick('K', 0.0, 0.0);
      manager.sendClassicToggle('M', false);
      manager.sendIsRunningCommand(false);
      _resetControlValues();
    }
  }

  void _resetControlValues() {
    _throttleValue = 0;
    _turnValue = 0;
    _leftJoystickX = 0;
    _leftJoystickY = 0;
    _rightJoystickX = 0;
    _rightJoystickY = 0;
  }

  void _openCalibration() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const CalibrationScreen()),
    );
  }

  void _showBluetoothDialog() {
    showDialog(
      context: context,
      builder: (context) => const BluetoothConnectionDialog(),
    );
  }

  void _showCodeInfoDialog() {
    showDialog(
      context: context,
      builder: (context) => const CodeInfoDialog(),
    );
  }

  void _onDancePressed() {
    final manager = context.read<BluetoothManager>();

    manager.sendActionCommand(RobotActionCodes.dance);
    if (manager.mode != BluetoothMode.ble) {
      manager.sendClassicCommand('D');
    }
  }

  void _onVoiceToggle() {
    setState(() {
      _voiceCommandEnabled = !_voiceCommandEnabled;
    });
    final manager = context.read<BluetoothManager>();
    if (manager.mode == BluetoothMode.classic) {
      manager.sendClassicToggle('V', _voiceCommandEnabled);
    }
  }

  void _onStandSitToggle() {
    setState(() {
      _isStanding = !_isStanding;
    });
    final manager = context.read<BluetoothManager>();

    manager.sendActionCommand(_isStanding ? RobotActionCodes.standUp : RobotActionCodes.sitDown);
    if (manager.mode == BluetoothMode.classic) {
      // Pose toggle: P/p (Stand/Sit)
      manager.sendClassicToggle('P', _isStanding);
    }
  }
}

class _RateLimitedSender<T> {
  _RateLimitedSender({
    required this.onSend,
    this.minIntervalProvider,
    this.equals,
  }) : minInterval = const Duration(milliseconds: 50);

  final void Function(T value) onSend;
  final Duration minInterval;
  final Duration Function()? minIntervalProvider;
  final bool Function(T a, T b)? equals;

  DateTime? _lastSent;
  Timer? _pendingTimer;
  T? _pendingValue;
  T? _lastSentValue;

  Duration get _effectiveInterval => minIntervalProvider?.call() ?? minInterval;

  bool _isSame(T a, T b) {
    final cmp = equals;
    return cmp != null ? cmp(a, b) : a == b;
  }

  void update(T value) {
    if (_pendingValue == null && _lastSentValue != null && _isSame(value, _lastSentValue as T)) {
      return;
    }

    final now = DateTime.now();
    final interval = _effectiveInterval;
    final elapsed = _lastSent == null ? interval : now.difference(_lastSent!);
    if (_lastSent == null || elapsed >= interval) {
      _dispatch(value);
    } else {
      final delay = interval - elapsed;
      _pendingValue = value;
      _pendingTimer?.cancel();
      _pendingTimer = Timer(delay, () {
        if (_pendingValue != null) {
          _dispatch(_pendingValue as T);
        }
      });
    }
  }

  void forceSend(T value) {
    _dispatch(value, force: true);
  }

  void _dispatch(T value, {bool force = false}) {
    _pendingTimer?.cancel();
    _pendingTimer = null;
    _pendingValue = null;

    if (!force && _lastSentValue != null && _isSame(value, _lastSentValue as T)) {
      return;
    }

    onSend(value);
    _lastSentValue = value;
    _lastSent = DateTime.now();
  }

  void dispose() {
    _pendingTimer?.cancel();
    _pendingTimer = null;
    _pendingValue = null;
  }
}

class _GlobalSendQueue {
  final _queue = <_QueuedMessage>[];
  Timer? _processTimer;
  bool _isProcessing = false;
  static const _minInterval = Duration(milliseconds: 50);

  void enqueue(void Function() sendFn, {required String channel}) {
    // Remove old message from same channel (keep only latest)
    _queue.removeWhere((msg) => msg.channel == channel);
    _queue.add(_QueuedMessage(sendFn, channel));
    _scheduleProcess();
  }

  void _scheduleProcess() {
    if (_isProcessing || _queue.isEmpty) return;
    _processTimer ??= Timer(_minInterval, _processNext);
  }

  void _processNext() {
    _processTimer = null;
    if (_queue.isEmpty) {
      _isProcessing = false;
      return;
    }

    _isProcessing = true;
    final msg = _queue.removeAt(0);
    msg.sendFn();

    if (_queue.isNotEmpty) {
      _processTimer = Timer(_minInterval, _processNext);
    } else {
      _isProcessing = false;
    }
  }

  void dispose() {
    _processTimer?.cancel();
    _queue.clear();
  }
}

class _QueuedMessage {
  final void Function() sendFn;
  final String channel;
  _QueuedMessage(this.sendFn, this.channel);
}
