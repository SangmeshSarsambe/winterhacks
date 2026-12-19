import 'package:flutter/material.dart';

import '../theme.dart';

/// The app's button: filled for the main action, tinted for the others.
/// Long labels and large system text shrink to fit instead of being cut off.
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
    final colour = danger ? MapColors.danger : MapColors.blue;
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: Size.fromHeight(height),
        backgroundColor: filled ? colour : colour.withValues(alpha: 0.1),
        foregroundColor: filled ? Colors.white : colour,
        disabledBackgroundColor: MapColors.fill,
        disabledForegroundColor: MapColors.textMuted,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 21), const SizedBox(width: 6)],
            Text(label, maxLines: 1),
          ],
        ),
      ),
    );
  }
}
