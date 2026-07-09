import 'dart:async';

import 'package:sensors_plus/sensors_plus.dart';

import 'remote_client.dart';

/// Streams gyroscope samples into mouse deltas for the RemoteTV server.
///
/// Phone held in portrait, screen facing user:
/// - gyro Y (yaw)   → mouse X
/// - gyro X (pitch) → mouse Y (inverted so tilt-up moves cursor up)
class AirMouseController {
  AirMouseController(this._client);

  final RemoteTvClient _client;

  StreamSubscription<GyroscopeEvent>? _sub;
  Timer? _flushTimer;

  double _accDx = 0;
  double _accDy = 0;
  bool _enabled = false;

  /// Higher = faster cursor. Tuned for rad/s gyro samples.
  double sensitivity = 28.0;

  /// How often accumulated deltas are flushed to the socket.
  Duration flushInterval = const Duration(milliseconds: 40);

  bool get enabled => _enabled;

  void setEnabled(bool value) {
    if (value == _enabled) return;
    _enabled = value;
    if (value) {
      _start();
    } else {
      _stop();
    }
  }

  void _start() {
    _accDx = 0;
    _accDy = 0;
    _sub?.cancel();
    _flushTimer?.cancel();

    _sub = gyroscopeEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(_onGyro);

    _flushTimer = Timer.periodic(flushInterval, (_) => _flush());
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    _flushTimer?.cancel();
    _flushTimer = null;
    _accDx = 0;
    _accDy = 0;
  }

  void _onGyro(GyroscopeEvent event) {
    // Portrait: yaw → X, pitch → Y (invert pitch for natural aim).
    _accDx += event.y * sensitivity;
    _accDy += -event.x * sensitivity;
  }

  void _flush() {
    if (!_enabled || !_client.isConnected) return;
    final dx = _accDx;
    final dy = _accDy;
    _accDx = 0;
    _accDy = 0;
    _client.sendMouse(dx, dy);
  }

  void dispose() {
    _stop();
  }
}
