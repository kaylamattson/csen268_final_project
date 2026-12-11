import 'package:flutter/material.dart';
import '../models/sensor_kind.dart';
import '../theme/app_colors.dart';
import '../widgets/app_text.dart';
import '../widgets/sensor_badge.dart';
import 'practice_challenge_page.dart';

class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  String _sensorTitle(SensorKind kind) {
    switch (kind) {
      case SensorKind.direction:
        return 'Compass';
      case SensorKind.tilt:
        return 'Tilt';
      case SensorKind.light:
        return 'Flashlight';
    }
  }

  String _sensorHint(SensorKind kind) {
    switch (kind) {
      case SensorKind.direction:
        return 'Heading & angle';
      case SensorKind.tilt:
        return 'Pitch & roll';
      case SensorKind.light:
        return 'Brightness level';
    }
  }

  void _openPractice(BuildContext context, SensorKind kind) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PracticeChallengePage(kind: kind),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 24, 26, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Practice',
            style: TextStyle(
              fontSize: 52,
              fontWeight: FontWeight.w800,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 6),
          labelText(
            'Warm up and fine-tune each sensor with zero pressure.',
            color: const Color(0xFF68767A),
            size: 16,
          ),
          const SizedBox(height: 20),

          // Free Play Mode banner
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: C.pale,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: C.teal.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: C.ink,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      heading('Free Play Mode', size: 19, color: C.ink),
                      const SizedBox(height: 2),
                      labelText(
                        'Tap any sensor below to jump into a solo drill.',
                        size: 14,
                        color: const Color(0xFF3E5256),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Three consistent horizontal practice tiles
          for (final kind in SensorKind.values) ...[
            _HorizontalPracticeTile(
              title: _sensorTitle(kind),
              subtitle: _sensorHint(kind),
              badge: SensorBadge(kind, size: 54),
              onTap: () => _openPractice(context, kind),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class _HorizontalPracticeTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget badge;
  final VoidCallback onTap;

  const _HorizontalPracticeTile({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.black12),
          ),
          child: Row(
            children: [
              badge,
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading(title, size: 20, color: Colors.black),
                    const SizedBox(height: 2),
                    labelText(
                      subtitle,
                      size: 13,
                      color: Colors.black54,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 24,
                color: Colors.black45,
              ),
            ],
          ),
        ),
      ),
    );
  }
}