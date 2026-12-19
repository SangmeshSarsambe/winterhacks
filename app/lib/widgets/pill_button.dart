import 'package:flutter/material.dart';

import '../theme.dart';

class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.filled = false,
    this.danger = false,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool filled;
  final bool danger;
  final double height;

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    final size = Size.fromHeight(height);
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 8)],
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
    if (filled) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(backgroundColor: MapColors.blue, shape: shape, minimumSize: size),
        child: child,
      );
    }
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: size,
        foregroundColor: danger ? MapColors.danger : MapColors.blue,
        side: const BorderSide(color: MapColors.line),
      ),
      child: child,
    );
  }
}
