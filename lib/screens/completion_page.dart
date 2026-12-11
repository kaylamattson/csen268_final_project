import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../models/sensor_kind.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/app_text.dart';
import '../widgets/pill_button.dart';
import '../widgets/sensor_badge.dart';
import '../widgets/metric_card.dart';

import 'share_dialog.dart';
import 'tabs_page.dart';
import '../models/challenge_result.dart';
import '../repositories/challenge_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class CompletionPage extends StatefulWidget {
  final String resultId;

  const CompletionPage({
    super.key,
    required this.resultId,
  });

  @override
  State<CompletionPage> createState() => _CompletionPageState();
}

class _CompletionPageState extends State<CompletionPage> {
  late final Future<ChallengeResult?> resultFuture;
  late final Future<int> streakFuture;

  final ChallengeRepository _challengeRepository = ChallengeRepository();

  @override
  void initState() {
    super.initState();

    resultFuture = _challengeRepository.getResult(widget.resultId);
    streakFuture = _challengeRepository.getCurrentStreak();
  }

  String formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;

    return '${minutes.toString().padLeft(2, '0')}:'
        '${remainingSeconds.toString().padLeft(2, '0')}';
  }

  String formatError(dynamic value, String unit) {
    if (value is! num) return '—';

    return '${value.toStringAsFixed(1)}$unit';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ChallengeResult?>(
      future: resultFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Base(
            child: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        if (snapshot.hasError) {
          return Base(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load your results:\n'
                  '${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        final result = snapshot.data;

        if (result == null) {
          return const Base(
            child: Center(
              child: Text('Challenge results not found.'),
            ),
          );
        }

        final duration = result.totalDurationSeconds;

        final directionError = result.directionError;
        final tiltError = result.tiltError;
        final lightError = result.lightError;

        final accuracy = result.accuracy;

        final challengeDate = result.challengeDate;

        return Base(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                24,
                16,
                24,
                20,
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.emoji_events_outlined,
                    size: 74,
                    color: Color(0xFF222227),
                  ),

                  const SizedBox(height: 12),

                  // Completion banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: C.ink,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        heading(
                          'You Did It!',
                          size: 32,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 6),
                        labelText(
                          'Completed today’s challenge in',
                          color: Colors.white,
                        ),
                        heading(
                          formatDuration(duration),
                          size: 24,
                          color: Colors.white,
                        ),
                        if (challengeDate.isNotEmpty)
                          labelText(
                            challengeDate,
                            color: Colors.white70,
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Day Streak + Accuracy row
                  FutureBuilder<int>(
                    future: streakFuture,
                    builder: (context, streakSnapshot) {
                      final streak = streakSnapshot.data;
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          SizedBox(
                            width: 135,
                            child: MetricCard(
                              value: streak == null ? '—' : '$streak',
                              title: 'Day Streak',
                            ),
                          ),
                          SizedBox(
                            width: 135,
                            child: MetricCard(
                              value: accuracy == null
                                  ? '—'
                                  : '${accuracy.toStringAsFixed(1)}%',
                              title: 'Accuracy',
                            ),
                          ),
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 14),

                  // Today's Results
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    decoration: BoxDecoration(
                      color: C.teal,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        heading(
                          'Today’s Results',
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(height: 16),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            SensorBadge(
                              SensorKind.direction,
                              size: 68,
                            ),
                            SensorBadge(
                              SensorKind.tilt,
                              size: 68,
                            ),
                            SensorBadge(
                              SensorKind.light,
                              size: 68,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: labelText(
                                '${formatError(directionError, '°')}\noff target',
                                size: 14,
                                color: Colors.black,
                                align: TextAlign.center,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: labelText(
                                '${formatError(tiltError, '°')}\noff target',
                                size: 14,
                                color: Colors.black,
                                align: TextAlign.center,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: labelText(
                                '${formatError(lightError, '%')}\noff target',
                                size: 14,
                                color: Colors.black,
                                align: TextAlign.center,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Existing Share Results dialog
                  Pill(
                    text: 'Share Results',
                    color: C.pale,
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => ShareDialog(
                        resultData: {
                          'completedAt': Timestamp.now(),
                          'challengeDate': challengeDate,
                          'totalDurationSeconds': duration,
                          'directionError': directionError,
                          'tiltError': tiltError,
                          'lightError': lightError,
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  Pill(
                    text: 'Back to Home',
                    onTap: () => Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const TabsPage(),
                      ),
                      (_) => false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}