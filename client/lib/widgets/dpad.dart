import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Circular TV-style D-pad with center OK.
class DPad extends StatelessWidget {
  const DPad({
    super.key,
    required this.onCommand,
    this.size = 280,
  });

  final void Function(String command) onCommand;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ring = size * 0.42;
    final okSize = size * 0.34;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF1A1F26),
              border: Border.all(color: const Color(0xFF2E3640), width: 2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
          ),
          _ArrowButton(
            icon: Icons.keyboard_arrow_up_rounded,
            alignment: Alignment.topCenter,
            padding: EdgeInsets.only(top: size * 0.08),
            hitSize: ring,
            onTap: () => onCommand('UP'),
          ),
          _ArrowButton(
            icon: Icons.keyboard_arrow_down_rounded,
            alignment: Alignment.bottomCenter,
            padding: EdgeInsets.only(bottom: size * 0.08),
            hitSize: ring,
            onTap: () => onCommand('DOWN'),
          ),
          _ArrowButton(
            icon: Icons.keyboard_arrow_left_rounded,
            alignment: Alignment.centerLeft,
            padding: EdgeInsets.only(left: size * 0.08),
            hitSize: ring,
            onTap: () => onCommand('LEFT'),
          ),
          _ArrowButton(
            icon: Icons.keyboard_arrow_right_rounded,
            alignment: Alignment.centerRight,
            padding: EdgeInsets.only(right: size * 0.08),
            hitSize: ring,
            onTap: () => onCommand('RIGHT'),
          ),
          _OkButton(
            size: okSize,
            onTap: () => onCommand('OK'),
          ),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.alignment,
    required this.padding,
    required this.hitSize,
    required this.onTap,
  });

  final IconData icon;
  final Alignment alignment;
  final EdgeInsets padding;
  final double hitSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Padding(
        padding: padding,
        child: _Pressable(
          onTap: onTap,
          child: SizedBox(
            width: hitSize * 0.55,
            height: hitSize * 0.55,
            child: Icon(icon, size: 42, color: const Color(0xFFE8EEF5)),
          ),
        ),
      ),
    );
  }
}

class _OkButton extends StatelessWidget {
  const _OkButton({required this.size, required this.onTap});

  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _Pressable(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B6CB0), Color(0xFF1A4F86)],
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x662B6CB0),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: const Text(
          'OK',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 22,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}

class _Pressable extends StatefulWidget {
  const _Pressable({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 80),
        child: widget.child,
      ),
    );
  }
}
