import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/air_mouse.dart';
import 'services/discovery.dart';
import 'services/remote_client.dart';
import 'widgets/dpad.dart';
import 'widgets/number_pad.dart';
import 'widgets/track_pad.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  runApp(const RemoteTvApp());
}

class RemoteTvApp extends StatelessWidget {
  const RemoteTvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RemoteTV',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0E12),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF3B82F6),
          secondary: Color(0xFF60A5FA),
          surface: Color(0xFF12171E),
        ),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF161C24),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF2A3340)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF2A3340)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF3B82F6)),
          ),
          hintStyle: const TextStyle(color: Color(0xFF6B7785)),
        ),
      ),
      home: const RemoteHomePage(),
    );
  }
}

class RemoteHomePage extends StatefulWidget {
  const RemoteHomePage({super.key});

  @override
  State<RemoteHomePage> createState() => _RemoteHomePageState();
}

class _RemoteHomePageState extends State<RemoteHomePage>
    with WidgetsBindingObserver {
  static const _prefHost = 'server_host';

  final _hostController = TextEditingController();
  final _client = RemoteTvClient();
  late final AirMouseController _airMouse;

  RemoteLinkState _conn = RemoteLinkState.disconnected;
  String? _statusDetail;
  bool _airMouseOn = false;
  bool _busy = false;
  bool _scanning = false;
  bool _trackpadActive = false;
  bool _screenOff = false;
  DateTime? _screenToggleAt;

  /// Stay connected unless user taps Ngắt.
  bool _wantConnected = true;
  bool _reconnectScheduled = false;
  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _airMouse = AirMouseController(_client);
    _client.onStateChanged = (state, detail) {
      if (!mounted) return;
      setState(() {
        _conn = state;
        _statusDetail = detail;
        if (state != RemoteLinkState.connected && _airMouseOn) {
          _airMouseOn = false;
          _airMouse.setEnabled(false);
        }
      });
      if (state == RemoteLinkState.connected) {
        _reconnectAttempt = 0;
        _cancelReconnect();
      } else if (state == RemoteLinkState.disconnected && _wantConnected) {
        _scheduleReconnect();
      }
    };
    _bootstrap();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _wantConnected) {
      // Phone screen on / app back to foreground — reconnect if needed.
      if (!_client.isConnected) {
        _reconnectAttempt = 0;
        _scheduleReconnect(immediate: true);
      }
    }
  }

  Future<void> _bootstrap() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefHost);
    if (saved != null && saved.isNotEmpty && mounted) {
      setState(() => _hostController.text = saved);
    }
    await _ensureConnected(auto: true);
  }

  Future<void> _saveHost(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefHost, value);
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _reconnectScheduled = false;
  }

  void _scheduleReconnect({bool immediate = false}) {
    if (!_wantConnected || !mounted) return;
    if (_client.isConnected) return;
    if (_reconnectScheduled && !immediate) return;

    _cancelReconnect();
    _reconnectScheduled = true;
    final delay = immediate
        ? Duration.zero
        : Duration(
            milliseconds: (800 * (1 << _reconnectAttempt.clamp(0, 4)))
                .clamp(800, 12000),
          );
    _reconnectTimer = Timer(delay, () async {
      _reconnectScheduled = false;
      if (!mounted || !_wantConnected || _client.isConnected) return;
      final ok = await _ensureConnected(auto: true);
      if (!ok && mounted && _wantConnected && !_client.isConnected) {
        _reconnectAttempt++;
        _scheduleReconnect();
      }
    });
  }

  /// Prefer last known host, then LAN discovery. Returns true if connected.
  Future<bool> _ensureConnected({required bool auto}) async {
    if (_busy || _scanning || _client.isConnected) {
      return _client.isConnected;
    }

    final saved = _hostController.text.trim();
    if (saved.isNotEmpty) {
      setState(() {
        _busy = true;
        _statusDetail = 'Đang kết nối…';
      });
      try {
        await _client.connect(saved);
        return true;
      } catch (_) {
        // Fall through to discovery.
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }

    return _findAndConnect(auto: auto);
  }

  Future<void> _toggleConnect() async {
    if (_busy || _scanning) return;
    if (_client.isConnected) {
      _wantConnected = false;
      _cancelReconnect();
      setState(() => _busy = true);
      try {
        await _client.disconnect();
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }

    _wantConnected = true;
    _reconnectAttempt = 0;
    final ok = await _ensureConnected(auto: false);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không kết nối được. Cùng Wi-Fi và bật server chưa?'),
        ),
      );
    }
  }

  Future<bool> _findAndConnect({required bool auto}) async {
    if (_busy || _scanning || _client.isConnected) {
      return _client.isConnected;
    }
    setState(() {
      _scanning = true;
      _statusDetail = 'Scanning LAN…';
    });
    try {
      final found = await ServerDiscovery.find();
      if (!mounted) return false;
      if (found == null) {
        if (!auto) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Không tìm thấy PC. Cùng Wi-Fi và bật server chưa?'),
            ),
          );
        }
        setState(() => _statusDetail = 'No server found');
        return false;
      }
      setState(() => _hostController.text = found.hostPort);
      await _saveHost(found.hostPort);
      setState(() => _busy = true);
      await _client.connect(found.hostPort);
      return true;
    } catch (e) {
      if (mounted && !auto) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Discover failed: $e')),
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _scanning = false;
          _busy = false;
        });
      }
    }
  }

  void _send(String command) {
    if (!_client.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Not connected')),
      );
      return;
    }
    _client.sendKey(command);
  }

  void _sendMouse(double dx, double dy) {
    if (!_client.isConnected) return;
    _client.sendMouse(dx, dy);
  }

  void _onAirMouseChanged(bool value) {
    if (value && !_client.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connect to PC first')),
      );
      return;
    }
    setState(() => _airMouseOn = value);
    _airMouse.setEnabled(value);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelReconnect();
    _wantConnected = false;
    _airMouse.dispose();
    _client.disconnect();
    _hostController.dispose();
    super.dispose();
  }

  Color get _statusColor {
    switch (_conn) {
      case RemoteLinkState.connected:
        return const Color(0xFF22C55E);
      case RemoteLinkState.connecting:
        return const Color(0xFFF59E0B);
      case RemoteLinkState.disconnected:
        return const Color(0xFFEF4444);
    }
  }

  String get _statusLabel {
    switch (_conn) {
      case RemoteLinkState.connected:
        return 'Connected';
      case RemoteLinkState.connecting:
        return 'Connecting…';
      case RemoteLinkState.disconnected:
        return 'Disconnected';
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = _conn == RemoteLinkState.connected;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
          child: CustomScrollView(
            physics: _trackpadActive
                ? const NeverScrollableScrollPhysics()
                : const BouncingScrollPhysics(),
            slivers: [
              // First screen: big trackpad + larger D-pad / function keys.
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  children: [
                    Expanded(
                      child: TrackPad(
                        sensitivity: 7.0,
                        onMove: _sendMouse,
                        onLeftClick: () => _send('CLICK'),
                        onRightClick: () => _send('RCLICK'),
                        onInteracting: (active) {
                          if (_trackpadActive == active) return;
                          setState(() => _trackpadActive = active);
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 320,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final size = constraints.biggest.shortestSide
                                      .clamp(200.0, 280.0);
                                  return DPad(onCommand: _send, size: size);
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 5,
                            child: _buildRightControls(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Below the fold: number pad + connect / air mouse.
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Kênh / số',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF8B97A8),
                        ),
                      ),
                      const SizedBox(height: 8),
                      NumberPad(onDigit: _send, compact: true),
                      const SizedBox(height: 16),
                      const Divider(height: 1, color: Color(0xFF1E293B)),
                      const SizedBox(height: 12),
                      _buildStatusRow(),
                      const SizedBox(height: 8),
                      _buildConnectBar(connected),
                      const SizedBox(height: 8),
                      _buildAirMouseToggle(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleScreen() {
    // Prevent accidental double-tap (OFF then immediate ON).
    final now = DateTime.now();
    if (_screenToggleAt != null &&
        now.difference(_screenToggleAt!) < const Duration(milliseconds: 600)) {
      return;
    }
    _screenToggleAt = now;

    if (_screenOff) {
      _send('SCREEN_ON');
      setState(() => _screenOff = false);
    } else {
      _send('SCREEN_OFF');
      setState(() => _screenOff = true);
    }
  }

  Widget _buildRightControls() {
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _CompactAction(
                  label: 'RETURN',
                  icon: Icons.arrow_back_rounded,
                  color: const Color(0xFF334155),
                  onTap: () => _send('BACK'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _CompactAction(
                  label: 'EXIT',
                  icon: Icons.close_rounded,
                  color: const Color(0xFF7F1D1D),
                  onTap: () => _send('EXIT'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _CompactAction(
                  label: 'QUIT',
                  icon: Icons.power_settings_new_rounded,
                  color: const Color(0xFF9A3412),
                  onTap: () => _send('QUIT'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _CompactAction(
                  label: 'VOL −',
                  icon: Icons.volume_down_rounded,
                  color: const Color(0xFF1E293B),
                  onTap: () => _send('VOL_DOWN'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _CompactAction(
                  label: 'VOL +',
                  icon: Icons.volume_up_rounded,
                  color: const Color(0xFF1E3A5F),
                  onTap: () => _send('VOL_UP'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _CompactAction(
                  label: _screenOff ? 'BẬT MH' : 'TẮT MH',
                  icon: _screenOff ? Icons.tv_rounded : Icons.tv_off_rounded,
                  color: _screenOff
                      ? const Color(0xFF2563EB)
                      : const Color(0xFF0F766E),
                  onTap: _toggleScreen,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _CompactAction(
                  label: 'TẮT MÁY',
                  icon: Icons.power_off_rounded,
                  color: const Color(0xFF7F1D1D),
                  onTap: () => _send('FORCE_SHUTDOWN'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConnectBar(bool connected) {
    final blocked = _busy || _scanning;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _hostController,
            enabled: !connected && !blocked,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _toggleConnect(),
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'IP:port',
              prefixIcon: Icon(Icons.lan_outlined, size: 18),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          height: 36,
          child: FilledButton(
            onPressed: blocked ? null : _toggleConnect,
            style: FilledButton.styleFrom(
              backgroundColor:
                  connected ? const Color(0xFF334155) : const Color(0xFF2563EB),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              connected ? 'Ngắt' : 'Kết nối',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          height: 36,
          width: 36,
          child: IconButton.outlined(
            onPressed: (connected || blocked)
                ? null
                : () {
                    _wantConnected = true;
                    _reconnectAttempt = 0;
                    _findAndConnect(auto: false);
                  },
            tooltip: 'Tìm PC',
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              side: const BorderSide(color: Color(0xFF2A3340)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: _scanning
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.radar, size: 18),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusRow() {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: _statusColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: _statusColor.withValues(alpha: 0.5), blurRadius: 4),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Text(
          _statusLabel,
          style: TextStyle(
            color: _statusColor,
            fontWeight: FontWeight.w600,
            fontSize: 11,
          ),
        ),
        if (_statusDetail != null && _conn == RemoteLinkState.connected) ...[
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _statusDetail!,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Color(0xFF6B7785)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAirMouseToggle() {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF12171E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF243041)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.mouse_outlined,
            size: 18,
            color: _airMouseOn ? const Color(0xFF60A5FA) : const Color(0xFF8B97A8),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Chuột bay',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch.adaptive(
              value: _airMouseOn,
              onChanged: _onAirMouseChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactAction extends StatefulWidget {
  const _CompactAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_CompactAction> createState() => _CompactActionState();
}

class _CompactActionState extends State<_CompactAction> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        HapticFeedback.mediumImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.96 : 1,
        duration: const Duration(milliseconds: 80),
        child: Container(
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, color: Colors.white, size: 18),
              const SizedBox(height: 2),
              Text(
                widget.label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
