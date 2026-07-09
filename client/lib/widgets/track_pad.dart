import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Pan recognizer that claims the arena immediately so parent ScrollViews
/// cannot steal vertical drags from the trackpad.
class _EagerPanGestureRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Touch trackpad: drag to move cursor, tap to left-click.
class TrackPad extends StatefulWidget {
  const TrackPad({
    super.key,
    required this.onMove,
    required this.onLeftClick,
    required this.onRightClick,
    this.sensitivity = 7.0,
    this.height,
    this.onInteracting,
  });

  final void Function(double dx, double dy) onMove;
  final VoidCallback onLeftClick;
  final VoidCallback onRightClick;
  final double sensitivity;

  /// Fixed height. If null, the pad surface expands to fill parent.
  final double? height;

  /// Called when a finger starts/stops interacting with the pad surface.
  final ValueChanged<bool>? onInteracting;

  @override
  State<TrackPad> createState() => _TrackPadState();
}

class _TrackPadState extends State<TrackPad> {
  Offset? _last;
  bool _moved = false;
  bool _fingerDown = false;
  double _carryX = 0;
  double _carryY = 0;

  void _begin(Offset local) {
    _last = local;
    _moved = false;
    _carryX = 0;
    _carryY = 0;
    widget.onInteracting?.call(true);
    setState(() => _fingerDown = true);
  }

  void _move(Offset local) {
    final prev = _last;
    if (prev == null) return;
    final delta = local - prev;
    _last = local;
    if (delta.distance > 1.2) {
      _moved = true;
    }
    _carryX += delta.dx * widget.sensitivity;
    _carryY += delta.dy * widget.sensitivity;
    final dx = _carryX.truncateToDouble();
    final dy = _carryY.truncateToDouble();
    _carryX -= dx;
    _carryY -= dy;
    if (dx != 0 || dy != 0) {
      widget.onMove(dx, dy);
    }
  }

  void _end({required bool cancelled}) {
    _last = null;
    _carryX = 0;
    _carryY = 0;
    widget.onInteracting?.call(false);
    final shouldClick = !cancelled && !_moved && _fingerDown;
    setState(() => _fingerDown = false);
    _moved = false;
    if (shouldClick) {
      HapticFeedback.lightImpact();
      widget.onLeftClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        _EagerPanGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<_EagerPanGestureRecognizer>(
          _EagerPanGestureRecognizer.new,
          (_EagerPanGestureRecognizer instance) {
            instance.onStart = (details) {
              _begin(details.localPosition);
            };
            instance.onUpdate = (details) {
              _move(details.localPosition);
            };
            instance.onEnd = (_) {
              _end(cancelled: false);
            };
            instance.onCancel = () {
              _end(cancelled: true);
            };
          },
        ),
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: double.infinity,
        decoration: BoxDecoration(
          color: _fingerDown
              ? const Color(0xFF1A2838)
              : const Color(0xFF12171E),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _fingerDown
                ? const Color(0xFF3B82F6)
                : const Color(0xFF243041),
            width: 2,
          ),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.touch_app_rounded, size: 36, color: Color(0xFF6B7785)),
              SizedBox(height: 8),
              Text(
                'Trackpad',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: Color(0xFF8B97A8),
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Vuốt = di chuột · Chạm = click trái',
                style: TextStyle(fontSize: 11, color: Color(0xFF5B6775)),
              ),
            ],
          ),
        ),
      ),
    );

    final pad = widget.height != null
        ? SizedBox(height: widget.height, child: surface)
        : Expanded(child: surface);

    return Column(
      children: [
        pad,
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ClickButton(
                label: 'Click trái',
                icon: Icons.mouse_outlined,
                color: const Color(0xFF1E3A5F),
                onTap: widget.onLeftClick,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ClickButton(
                label: 'Click phải',
                icon: Icons.more_horiz,
                color: const Color(0xFF334155),
                onTap: widget.onRightClick,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ClickButton extends StatefulWidget {
  const _ClickButton({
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
  State<_ClickButton> createState() => _ClickButtonState();
}

class _ClickButtonState extends State<_ClickButton> {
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
          height: 48,
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
