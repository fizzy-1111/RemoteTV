import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// LAN auto-detect for RemoteTV server via UDP broadcast.
class DiscoveredServer {
  const DiscoveredServer({
    required this.host,
    required this.port,
    required this.ws,
    this.name = 'RemoteTV',
  });

  final String host;
  final int port;
  final String ws;
  final String name;

  String get hostPort => '$host:$port';

  factory DiscoveredServer.fromJson(Map<String, dynamic> json, {String? fallbackHost}) {
    final host = (json['host'] as String?)?.trim().isNotEmpty == true
        ? json['host'] as String
        : (fallbackHost ?? '');
    final port = (json['port'] is int)
        ? json['port'] as int
        : int.tryParse('${json['port']}') ?? 8080;
    final ws = (json['ws'] as String?)?.trim().isNotEmpty == true
        ? json['ws'] as String
        : 'ws://$host:$port/ws';
    final name = (json['name'] as String?) ?? 'RemoteTV';
    return DiscoveredServer(host: host, port: port, ws: ws, name: name);
  }
}

class ServerDiscovery {
  static const magic = 'REMOTETV_DISCOVER';
  static const replyType = 'REMOTETV_SERVER';
  static const discoveryPort = 18080;

  /// Broadcast on the LAN and wait for the first valid server reply.
  static Future<DiscoveredServer?> find({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      socket.readEventsEnabled = true;

      final completer = Completer<DiscoveredServer?>();
      StreamSubscription<RawSocketEvent>? sub;

      void finish(DiscoveredServer? value) {
        if (!completer.isCompleted) {
          completer.complete(value);
        }
      }

      sub = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = socket?.receive();
        if (dg == null) return;
        try {
          final text = utf8.decode(dg.data);
          final data = jsonDecode(text);
          if (data is! Map<String, dynamic>) return;
          if (data['type'] != replyType) return;
          final server = DiscoveredServer.fromJson(
            data,
            fallbackHost: dg.address.address,
          );
          if (server.host.isEmpty) return;
          finish(server);
        } catch (_) {
          // ignore malformed packets
        }
      });

      final probe = utf8.encode(jsonEncode({
        'type': magic,
        'client': 'remotetv-flutter',
      }));

      // Common broadcast targets — covers typical home Wi-Fi setups.
      final targets = <InternetAddress>[
        InternetAddress('255.255.255.255'),
      ];

      for (final target in targets) {
        socket.send(probe, target, discoveryPort);
      }

      // A couple of retries help flaky Wi-Fi / sleepy phones.
      Timer.periodic(const Duration(milliseconds: 700), (timer) {
        if (completer.isCompleted) {
          timer.cancel();
          return;
        }
        for (final target in targets) {
          socket?.send(probe, target, discoveryPort);
        }
      });

      return await completer.future.timeout(
        timeout,
        onTimeout: () => null,
      ).whenComplete(() async {
        await sub?.cancel();
      });
    } finally {
      socket?.close();
    }
  }
}
