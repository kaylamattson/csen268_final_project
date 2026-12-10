import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../repositories/challenge_repository.dart';
import '../theme/app_colors.dart';
import '../models/sensor_kind.dart';
import '../widgets/app_text.dart';
import '../widgets/pill_button.dart';
import '../widgets/task_card.dart';
import 'challenge_page.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ChallengeRepository _challengeRepository = ChallengeRepository();
  bool _completedToday = false;
  bool _checkingStatus = true;

  @override
  void initState() {
    super.initState();
    _checkTodayCompletion();
  }

  Future<void> _checkTodayCompletion() async {
    try {
      final completed = await _challengeRepository.hasCompletedChallengeToday();
      if (!mounted) return;
      setState(() {
        _completedToday = completed;
        _checkingStatus = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingStatus = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLocked = _checkingStatus || _completedToday;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(30, 24, 30, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Sensle',
              style: TextStyle(
                fontSize: 56,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.account_circle_outlined,
                size: 38,
                color: Colors.black,
              ),
              tooltip: 'Profile',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ProfileScreen(),
                  ),
                );
              },
            ),
          ],
        ),

        const SizedBox(height: 10),
        Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
                color: C.teal, borderRadius: BorderRadius.circular(24)),
            child: Column(children: [
              Row(children: [
                const Icon(Icons.calendar_month_outlined,
                    color: C.ink, size: 32),
                const SizedBox(width: 14),
                Expanded(child: heading("Today's Challenge", size: 25))
              ]),
              Text(
                DateFormat('MMM d, yyyy').format(DateTime.now()),
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 20,
                ),
              ),
              const SizedBox(height: 20),
              labelText('3 tasks.\nHow fast can you complete them all?',
                  color: Colors.white, align: TextAlign.center, size: 18),
              const SizedBox(height: 8)
            ])),
        const SizedBox(height: 24),

        // Task cards are now fully non-interactive
        for (final s in SensorKind.values) ...[
          taskCard(s),
          const SizedBox(height: 18)
        ],

        const SizedBox(height: 16),
        Pill(
          text: _checkingStatus
              ? 'Loading...'
              : _completedToday
                  ? 'Completed Today'
                  : 'Start Challenge',
          color: isLocked ? Colors.grey.shade400 : C.darkTeal,
          textColor: Colors.white,
          width: double.infinity,
          onTap: isLocked
              ? () {}
              : () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ChallengePage()),
                  );
                  _checkTodayCompletion();
                },
        ),
        if (_completedToday) ...[
          const SizedBox(height: 10),
          labelText(
            'Come back at midnight for a new challenge.',
            align: TextAlign.center,
            size: 14,
          ),
        ],
      ]),
    );
  }
}