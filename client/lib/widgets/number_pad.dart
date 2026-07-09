import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 0–9 pad for channel entry (Kodi later).
class NumberPad extends StatelessWidget {
  const NumberPad({
    super.key,
    required this.onDigit,
    this.compact = false,
  });

  final void Function(String digit) onDigit;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const digits = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', ''],
    ];
    final gap = compact ? 6.0 : 8.0;
    final keyHeight = compact ? 44.0 : 48.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < digits.length; r++) ...[
          if (r > 0) SizedBox(height: gap),
          SizedBox(
            height: keyHeight,
            child: Row(
              children: [
                for (var c = 0; c < 3; c++) ...[
                  if (c > 0) SizedBox(width: gap),
                  Expanded(
                    child: digits[r][c].isEmpty
                        ? const SizedBox.expand()
                        : _DigitKey(
                            label: digits[r][c],
                            compact: compact,
                            onTap: () => onDigit(digits[r][c]),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DigitKey extends StatefulWidget {
  const _DigitKey({
    required this.label,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<_DigitKey> createState() => _DigitKeyState();
}

class _DigitKeyState extends State<_DigitKey> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.95 : 1,
        duration: const Duration(milliseconds: 70),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF1A2330),
            borderRadius: BorderRadius.circular(widget.compact ? 8 : 12),
            border: Border.all(color: const Color(0xFF2A3340)),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: widget.compact ? 18 : 20,
              fontWeight: FontWeight.w700,
              color: const Color(0xFFE8EEF5),
            ),
          ),
        ),
      ),
    );
  }
}
