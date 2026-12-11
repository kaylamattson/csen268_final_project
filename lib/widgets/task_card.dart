import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../models/sensor_kind.dart';
import 'app_text.dart';
import 'sensor_badge.dart';

Widget taskCard(SensorKind kind, [VoidCallback? onTap]) {
  final isInteractive = onTap != null;

  final content = Padding(
    padding: EdgeInsets.symmetric(
      horizontal: isInteractive ? 18 : 14,
      vertical: isInteractive ? 13 : 9,
    ),
    child: Row(
      children: [
        SensorBadge(kind, size: isInteractive ? 56 : 44),
        SizedBox(width: isInteractive ? 20 : 14),
        Expanded(
          child: heading(
            sensorName(kind),
            size: isInteractive ? 21 : 17,
            color: isInteractive ? Colors.black : Colors.black87,
          ),
        ),
      ],
    ),
  );

  if (!isInteractive) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black12),
      ),
      child: content,
    );
  }

  return Material(
    color: C.pale,
    borderRadius: BorderRadius.circular(20),
    elevation: 3,
    child: InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: content,
    ),
  );
}