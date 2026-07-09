import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/status.dart' as ws_status;
import 'package:web_socket_channel/web_socket_channel.dart';

enum RemoteLinkState { disconnected, connecting, connected }

typedef ConnectionCallback = void Function(RemoteLinkState state, String? detail);

/// Thin WebSocket client for RemoteTV server (`ws://host:port/ws`).
class RemoteTvClient {
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  RemoteLinkState _state = RemoteLinkState.disconnected;
  ConnectionCallback? onStateChanged;

  RemoteLinkState get state => _state;
  bool get isConnected => _state == RemoteLinkState.connected;

  void _setState(RemoteLinkState next, [String? detail]) {
    _state = next;
    onStateChanged?.call(next, detail);
  }

  /// [hostPort] accepts `192.168.1.10`, `192.168.1.10:8080`, or full `ws://.../ws`.
  Future<void> connect(String hostPort) async {
    await disconnect();
    final uri = _buildUri(hostPort);
    _setState(RemoteLinkState.connecting, uri.toString());

    try {
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 8));
      _channel = channel;
      _subscription = channel.stream.listen(
        (_) {},
        onError: (Object error) {
          _setState(RemoteLinkState.disconnected, error.toString());
          _cleanup();
        },
        onDone: () {
          _setState(RemoteLinkState.disconnected, 'closed');
          _cleanup();
        },
        cancelOnError: true,
      );
      _setState(RemoteLinkState.connected, uri.toString());
    } catch (e) {
      _cleanup();
      _setState(RemoteLinkState.disconnected, e.toString());
      rethrow;
    }
  }

  Future<void> disconnect() async {
    await _subscription?.cancel();
    _subscription = null;
    try {
      await _channel?.sink.close(ws_status.normalClosure);
    } catch (_) {}
    _channel = null;
    if (_state != RemoteLinkState.disconnected) {
      _setState(RemoteLinkState.disconnected);
    }
  }

  void sendKey(String command) {
    if (!isConnected) return;
    _channel!.sink.add(command);
  }

  void sendMouse(double dx, double dy) {
    if (!isConnected) return;
    if (dx.abs() < 0.01 && dy.abs() < 0.01) return;
    _channel!.sink.add(jsonEncode({
      'type': 'mouse',
      'dx': dx,
      'dy': dy,
    }));
  }

  void _cleanup() {
    _subscription = null;
    _channel = null;
  }

  static Uri _buildUri(String raw) {
    var text = raw.trim();
    if (text.isEmpty) {
      throw ArgumentError('Host is empty');
    }
    if (text.startsWith('ws://') || text.startsWith('wss://')) {
      final uri = Uri.parse(text);
      if (uri.path.isEmpty || uri.path == '/') {
        return uri.replace(path: '/ws');
      }
      return uri;
    }
    if (!text.contains(':')) {
      text = '$text:8080';
    }
    return Uri.parse('ws://$text/ws');
  }
}
