import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubits/challenge/challenge_cubit.dart';
import '../cubits/challenge/challenge_state.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../services/flashlight_controller.dart';
import '../models/challenge_result.dart';
import '../repositories/challenge_repository.dart';

import '../theme/app_colors.dart';
import '../models/sensor_kind.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/app_text.dart';
import '../widgets/pill_button.dart';
import '../widgets/sensor_badge.dart';
import 'completion_page.dart';
import 'package:intl/intl.dart';
import 'package:flutter_compass/flutter_compass.dart';

class ChallengePage extends StatefulWidget {
  final int initialTask;

  const ChallengePage({super.key, this.initialTask = 0});

  @override
  State<ChallengePage> createState() => _ChallengePageState();
}

class _ChallengePageState extends State<ChallengePage> {
  late final ChallengeCubit _challengeCubit;

  int get current => _challengeCubit.state.currentTask;

  double? get lockedHeading => _challengeCubit.state.lockedHeading;
  bool get directionLocked => _challengeCubit.state.directionLocked;
  bool get directionReady => _challengeCubit.state.directionReady;

  double? get lockedTilt => _challengeCubit.state.lockedTilt;
  bool get tiltLocked => _challengeCubit.state.tiltLocked;
  bool get tiltReady => _challengeCubit.state.tiltReady;

  double? get lockedLight => _challengeCubit.state.lockedLight;
  bool get lightLocked => _challengeCubit.state.lightLocked;

  bool _savingResults = false;
  final ChallengeRepository _challengeRepository = ChallengeRepository();

  late final String _todayKey;

  // Direction Challenge
  late final double targetDirection;

  double? currentHeading;
  double? startingHeading;
  bool isPhoneFlat = false;
  final Stopwatch _challengeStopwatch = Stopwatch();

  StreamSubscription<CompassEvent>? magnetometerSubscription;

  // Tilt Challenge
  late final double targetTilt;

  double? currentTilt;

  StreamSubscription<AccelerometerEvent>? accelerometerSubscription;

  // Flashlight Challenge (replaces ambient light only).
  late final int targetLight;
  final FlashlightController _flashlight = FlashlightController();
  double flashlightPercent = 50;
  bool flashlightReady = false;
  String? flashlightError;

  String getCardinalDirection(double degrees) {
    final heading = (degrees % 360 + 360) % 360;

    const directions = ['North', 'East', 'South', 'West'];

    final nearestIndex = (heading / 90).round() % 4;
    final nearestAngle = nearestIndex * 90.0;

    final offset = (heading - nearestAngle + 540) % 360 - 180;
    final angle = offset.abs();

    if (angle < 0.05) {
      return 'Due ${directions[nearestIndex]}';
    }

    final adjacentIndex = (nearestIndex + (offset > 0 ? 1 : 3)) % 4;

    final formattedAngle =
        angle.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

    return '$formattedAngle° ${directions[adjacentIndex]} '
        'of ${directions[nearestIndex]}';
  }

  @override
  void initState() {
    super.initState();

    _todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final dailyTargets = _DailyTargets.forDateKey(_todayKey);
    targetDirection = dailyTargets.direction;
    targetTilt = dailyTargets.tilt;
    targetLight = dailyTargets.light;

    _challengeCubit = ChallengeCubit(
      initialTask: widget.initialTask,
    );

    _challengeStopwatch.start();

    if (current == 0) {
      startDirectionSensor();
    } else if (current == 1) {
      startTiltSensor();
    } else if (current == 2) {
      startFlashlight();
    }
  }

  void startDirectionSensor() {
    accelerometerSubscription = accelerometerEventStream().listen((event) {
      if (!mounted || directionLocked) return;

      final tilt = math.atan2(
            math.sqrt(event.x * event.x + event.y * event.y),
            event.z,
          ) *
          (180 / math.pi);

      final flat = tilt <= 25;

      if (isPhoneFlat != flat) {
        setState(() {
          isPhoneFlat = flat;
          currentHeading = null;
        });
      }
    });

    magnetometerSubscription = FlutterCompass.events?.listen((event) {
      if (!mounted || !isPhoneFlat || directionLocked) return;

      final heading = event.heading;

      if (heading == null || !heading.isFinite) return;

      setState(() {
        currentHeading = (heading + 360) % 360;
      });
    });
  }

  void confirmDirectionReady() {
    if (!isPhoneFlat || currentHeading == null || directionReady) {
      return;
    }

    setState(() {
      startingHeading = currentHeading;
    });

    _challengeCubit.confirmDirectionReady();
  }

  void lockDirection() {
    if (currentHeading == null ||
        !directionReady ||
        directionLocked ||
        !isPhoneFlat) {
      return;
    }

    _challengeCubit.lockDirection(currentHeading!);

    magnetometerSubscription?.cancel();
    magnetometerSubscription = null;

    accelerometerSubscription?.cancel();
    accelerometerSubscription = null;
  }

  double get directionError {
    if (lockedHeading == null) return 0;

    final difference = (lockedHeading! - targetDirection).abs();

    return math.min(difference, 360 - difference);
  }

  Future<String> _saveResultsToFirestore() async {
    if (lockedHeading == null || lockedTilt == null || lockedLight == null) {
      throw StateError('All three tasks must be completed.');
    }

    _challengeStopwatch.stop();

    // Call Firebase Cloud Function to calculate accuracy.
    final callable =
        FirebaseFunctions.instance.httpsCallable('calculateChallengeAccuracy');

    final response = await callable.call({
      'directionError': directionError,
      'tiltError': tiltError,
      'targetLight': targetLight.toDouble(),
      'actualLight': lockedLight!.toDouble(),
    });

    final scores = Map<String, dynamic>.from(response.data as Map);

    debugPrint('Accuracy calculated by Cloud Functions: $scores');

    // Create result using server-calculated accuracy.
    final result = ChallengeResult(
      challengeDate: _todayKey,

      // Original measurements
      directionError: directionError,
      tiltError: tiltError,
      lightError: lightError.toDouble(),

      // Completion time
      totalDurationSeconds: _challengeStopwatch.elapsed.inSeconds,

      // Accuracy calculated by Firebase Cloud Functions
      directionAccuracy: (scores['directionAccuracy'] as num).toDouble(),
      tiltAccuracy: (scores['tiltAccuracy'] as num).toDouble(),
      // Flashlight uses percentage-point error, not the old lux formula.
      lightAccuracy: lightAccuracy,
      accuracy: ((scores['directionAccuracy'] as num).toDouble() +
              (scores['tiltAccuracy'] as num).toDouble() +
              lightAccuracy) /
          3.0,

      scoringVersion: 2,
    );

    final resultId = await _challengeRepository.saveResult(result);

    debugPrint('Saved challenge result: $resultId');

    return resultId;
  }

  Future<void> nextTask() async {
    if (_savingResults) return;

    // Require a locked answer before advancing.
    if (current == 0 && !directionLocked) return;
    if (current == 1 && !tiltLocked) return;
    if (current == 2 && !lightLocked) return;

    if (current < 2) {
      final previousTask = current;

      _challengeCubit.nextTask();

      // Direction -> Tilt
      if (previousTask == 0) {
        magnetometerSubscription?.cancel();
        magnetometerSubscription = null;

        startTiltSensor();
      }

      // Tilt -> Light
      if (previousTask == 1) {
        accelerometerSubscription?.cancel();
        accelerometerSubscription = null;

        startFlashlight();
      }
    } else {
      setState(() {
        _savingResults = true;
      });

      try {
        final resultId = await _saveResultsToFirestore();

        if (!mounted) return;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => CompletionPage(
              resultId: resultId,
            ),
          ),
        );
      } catch (error) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save results: $error'),
          ),
        );

        setState(() {
          _savingResults = false;
        });
      }
    }
  }

  void startTiltSensor() {
    accelerometerSubscription = accelerometerEventStream().listen((event) {
      final tiltRadians = math.atan2(
        event.y,
        event.z,
      );

      final tiltDegrees = tiltRadians * 180 / math.pi;

      if (!mounted || tiltLocked) return;

      setState(() {
        currentTilt = tiltDegrees;
      });
    });
  }

  void lockTilt() {
    if (!tiltReady || currentTilt == null || tiltLocked) return;

    _challengeCubit.lockTilt(currentTilt!);

    accelerometerSubscription?.cancel();
    accelerometerSubscription = null;
  }

  void confirmTiltReady() {
    if (currentTilt == null || currentTilt!.abs() > 5.0) {
      return;
    }

    _challengeCubit.confirmTiltReady();
  }

  String getTiltDirection(double angle) {
    if (angle.abs() < 0.5) {
      return 'Flat';
    }
    //coded for android studio how the phone works
    return angle < 0 ? 'Forward/Down' : 'Backward/Up';
  }

  double get tiltError {
    if (lockedTilt == null) return 0;
    final difference = (lockedTilt! - targetTilt + 540) % 360 - 180;
    return difference.abs();
  }

  Future<void> startFlashlight() async {
    setState(() {
      flashlightPercent = 50;
      flashlightReady = false;
      flashlightError = null;
    });

    try {
      await _flashlight.setBrightness(flashlightPercent);
      if (!mounted) return;
      setState(() => flashlightReady = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => flashlightError = 'Flashlight unavailable: $error');
    }
  }

  void updateFlashlight(double value) {
    if (lightLocked || !flashlightReady) return;

    setState(() => flashlightPercent = value);
    _flashlight.setBrightness(value).catchError((Object error) {
      if (!mounted) return;
      setState(() {
        flashlightReady = false;
        flashlightError = 'Could not change flashlight: $error';
      });
    });
  }

  void lockLight() {
    if (lightLocked || !flashlightReady) return;

    _challengeCubit.lockLight(flashlightPercent.round().toDouble());
    _flashlight.turnOff().catchError((Object error) {
      debugPrint('Failed to turn off flashlight: $error');
    });
  }

  int get lightError {
    if (lockedLight == null) return 0;
    return (lockedLight! - targetLight).abs().round();
  }

  // New flashlight score: 1 point deducted per percentage point off target.
  double get lightAccuracy {
    if (lockedLight == null) return 0.0;
    return (100.0 - lightError).clamp(0.0, 100.0).toDouble();
  }

  @override
  void dispose() {
    magnetometerSubscription?.cancel();
    accelerometerSubscription?.cancel();
    _flashlight.turnOff().catchError((Object error) {
      debugPrint('Failed to turn off flashlight: $error');
    });

    _challengeCubit.close();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ChallengeCubit>.value(
      value: _challengeCubit,
      child: BlocBuilder<ChallengeCubit, ChallengeState>(
        builder: (context, state) {
          final kind = SensorKind.values[state.currentTask];

          return Base(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(
                children: [
                  // Top navigation
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(
                          Icons.arrow_back_ios,
                          color: C.ink,
                          size: 28,
                        ),
                      ),

                      Expanded(
                        child: Column(
                          children: [
                            labelText(
                              'Task ${current + 1} of 3',
                              color: Colors.black,
                              size: 24,
                            ),
                            const SizedBox(height: 2),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(
                                3,
                                (i) => Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i == current
                                        ? Colors.black
                                        : Colors.black26,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Next appears only after locking Direction.
                      if ((current == 0 && directionLocked) ||
                          (current == 1 && tiltLocked) ||
                          current == 2 && lightLocked)
                        Pill(
                          text: current == 2 ? 'Done' : 'Next',
                          width: 100,
                          color: C.pale,
                          onTap: nextTask,
                        )
                      else
                        const SizedBox(width: 100),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Challenge instructions
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SensorBadge(kind),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            heading(
                              switch (kind) {
                                SensorKind.direction => 'Match the Direction',
                                SensorKind.tilt =>
                                  'Tilt ${targetTilt.abs().toStringAsFixed(0)}° '
                                      '${getTiltDirection(targetTilt)}',
                                SensorKind.light =>
                                  'Match $targetLight% Flashlight',
                              },
                              size: 20,
                            ),
                            const SizedBox(height: 5),
                            labelText(
                              switch (kind) {
                                SensorKind.direction =>
                                  'Hold your phone flat with the screen facing up. '
                                      'Rotate toward the target direction without seeing '
                                      'your live heading.',
                                SensorKind.tilt =>
                                  'Tilt your phone ${getTiltDirection(targetTilt).toLowerCase()} '
                                      'to ${targetTilt.abs().toStringAsFixed(0)} degrees.',
                                SensorKind.light =>
                                  'Use the slider to set your flashlight to '
                                      '$targetLight%. Your selected value is hidden.',
                              },
                              size: 14,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Scrollable body for sensor card + feedback
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          if (current == 0)
                            buildDirectionChallenge()
                          else
                            SizedBox(
                              height: current == 1 ? 275 : 350,
                              child: current == 1
                                  ? buildTiltChallenge()
                                  : buildLightChallenge(),
                            ),

                          const SizedBox(height: 16),

                          // Direction feedback
                          if (current == 0) ...[
                            if (!directionReady) ...[
                              labelText(
                                !isPhoneFlat
                                    ? 'Place your phone flat with the screen facing up.'
                                    : currentHeading == null
                                        ? 'Waiting for compass sensor...'
                                        : "Your phone is flat. Press I'm Ready!",
                                weight: FontWeight.w800,
                                align: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              if (isPhoneFlat && currentHeading != null)
                                Pill(
                                  text: "I'm Ready",
                                  width: 200,
                                  color: C.teal,
                                  onTap: confirmDirectionReady,
                                ),
                            ] else if (!directionLocked) ...[
                              labelText(
                                !isPhoneFlat
                                    ? 'Keep your phone flat to continue.'
                                    : currentHeading == null
                                        ? 'Waiting for compass sensor...'
                                        : 'Rotate toward your target direction!\n'
                                            'Your current angle is hidden.',
                                weight: FontWeight.w800,
                                align: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              if (isPhoneFlat && currentHeading != null)
                                Pill(
                                  text: 'Lock It In',
                                  width: 200,
                                  color: C.teal,
                                  onTap: lockDirection,
                                ),
                            ] else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: C.purplePale,
                                  borderRadius: BorderRadius.circular(21),
                                ),
                                child: Column(
                                  children: [
                                    heading(
                                      '${directionError.toStringAsFixed(1)}° off target',
                                      size: 22,
                                    ),
                                    const SizedBox(height: 6),
                                    labelText(
                                      directionError <= 5
                                          ? 'Great accuracy!'
                                          : directionError <= 15
                                              ? 'So close!'
                                              : 'Nice try!',
                                      weight: FontWeight.w800,
                                    ),
                                  ],
                                ),
                              ),
                          ] else if (current == 1) ...[
                            // TILT CHALLENGE
                            if (!tiltReady) ...[
                              labelText(
                                currentTilt == null
                                    ? 'Waiting for tilt sensor...'
                                    : currentTilt!.abs() <= 5
                                        ? 'Your phone is flat. Press I\'m Ready!'
                                        : 'Place your phone flat to begin.',
                                weight: FontWeight.w800,
                                align: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              if (currentTilt != null &&
                                  currentTilt!.abs() <= 5)
                                Pill(
                                  text: "I'm Ready",
                                  width: 200,
                                  color: C.teal,
                                  onTap: confirmTiltReady,
                                ),
                            ] else if (!tiltLocked) ...[
                              labelText(
                                'Tilt toward ${targetTilt.abs().toStringAsFixed(0)}°!\n'
                                'Your current angle is hidden.',
                                weight: FontWeight.w800,
                                align: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              Pill(
                                text: 'Lock It In',
                                width: 200,
                                color: C.teal,
                                onTap: lockTilt,
                              ),
                            ] else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: C.lightPink,
                                  borderRadius: BorderRadius.circular(21),
                                ),
                                child: Column(
                                  children: [
                                    heading(
                                      'Your Tilt: ${lockedTilt!.abs().toStringAsFixed(1)}° '
                                      '${getTiltDirection(lockedTilt!)}',
                                      size: 20,
                                    ),
                                    const SizedBox(height: 6),
                                    labelText(
                                      '${tiltError.toStringAsFixed(1)}° off target',
                                      weight: FontWeight.w800,
                                    ),
                                  ],
                                ),
                              ),
                          ] else ...[
                            // FLASHLIGHT CHALLENGE
                            if (!lightLocked) ...[
                              labelText(
                                flashlightError != null
                                    ? flashlightError!
                                    : !flashlightReady
                                        ? 'Starting flashlight...'
                                        : 'Match $targetLight%!\n'
                                            'Your selected level is hidden.',
                                weight: FontWeight.w800,
                                align: TextAlign.center,
                              ),
                              const SizedBox(height: 14),
                              if (flashlightReady && flashlightError == null)
                                Pill(
                                  text: 'Lock It In',
                                  width: 200,
                                  color: C.teal,
                                  onTap: lockLight,
                                ),
                            ] else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: C.limePale,
                                  borderRadius: BorderRadius.circular(21),
                                ),
                                child: Column(
                                  children: [
                                    heading(
                                      'Your Flashlight: ${lockedLight!.toStringAsFixed(0)}%',
                                      size: 20,
                                    ),
                                    const SizedBox(height: 6),
                                    labelText(
                                      '$lightError percentage points off target',
                                      weight: FontWeight.w800,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),
                  // Challenge progress
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: (current + 1) / 3,
                      backgroundColor: const Color(0xFFE4E4E4),
                      color: C.teal,
                      minHeight: 5,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // Direction challenge panel

  Widget buildDirectionChallenge() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: C.purpleDark,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: const EdgeInsets.symmetric(
        vertical: 16,
        horizontal: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.explore_outlined,
            color: Colors.white,
            size: 54,
          ),

          const SizedBox(height: 12),

          // Starting direction
          labelText(
            'YOUR STARTING DIRECTION',
            color: Colors.white70,
            weight: FontWeight.w800,
          ),

          const SizedBox(height: 4),

          heading(
            startingHeading == null
                ? 'Not started yet'
                : getCardinalDirection(startingHeading!),
            size: 22,
            color: Colors.white,
          ),

          const SizedBox(height: 16),

          // Target direction
          labelText(
            'YOUR TARGET',
            color: Colors.white70,
            weight: FontWeight.w800,
          ),

          const SizedBox(height: 4),

          heading(
            directionReady
                ? getCardinalDirection(targetDirection)
                : 'Press Ready to reveal',
            size: 26,
            color: Colors.white,
          ),

          // Only reveal after locking in
          if (directionLocked && lockedHeading != null) ...[
            const SizedBox(height: 16),
            labelText(
              'YOUR LOCKED DIRECTION',
              color: Colors.white70,
              weight: FontWeight.w800,
            ),
            const SizedBox(height: 4),
            heading(
              getCardinalDirection(lockedHeading!),
              size: 22,
              color: Colors.white,
            ),
          ],
        ],
      ),
    );
  }

  // Tilt challenge panel

  Widget buildTiltChallenge() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: C.lightPink,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 12,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.screen_rotation_outlined,
                color: C.ink,
                size: 40,
              ),
              const SizedBox(height: 8),
              if (!tiltReady) ...[
                labelText(
                  'STEP 1: STARTING POSITION',
                  color: C.ink,
                  weight: FontWeight.w800,
                ),
                const SizedBox(height: 6),
                heading(
                  '0° — Flat',
                  size: 26,
                  color: C.ink,
                ),
                const SizedBox(height: 6),
                labelText(
                  'Place your phone flat, screen facing up.',
                  color: C.ink,
                  size: 14,
                  align: TextAlign.center,
                ),
                const SizedBox(height: 6),
                labelText(
                  currentTilt == null
                      ? 'Waiting for sensor...'
                      : currentTilt!.abs() <= 5
                          ? 'Phone is flat! You are ready.'
                          : 'Adjust your phone until it is flat.',
                  color: C.ink,
                  weight: FontWeight.w800,
                  align: TextAlign.center,
                ),
              ] else ...[
                labelText(
                  'STEP 2: YOUR TARGET',
                  color: C.ink,
                  weight: FontWeight.w800,
                ),
                const SizedBox(height: 8),
                heading(
                  '${targetTilt.abs().toStringAsFixed(0)}°',
                  size: 40,
                  color: C.ink,
                ),
                const SizedBox(height: 4),
                labelText(
                  getTiltDirection(targetTilt),
                  color: C.ink,
                  weight: FontWeight.w800,
                ),
                const SizedBox(height: 8),
                labelText(
                  tiltLocked
                      ? 'Locked In!'
                      : 'Tilt toward your target, then lock it in.',
                  color: C.ink,
                  weight: FontWeight.w800,
                  align: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget buildLightChallenge() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: C.limePale,
        borderRadius: BorderRadius.circular(24),
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 16,
          ),
          child: Column(
            children: [
              const Icon(
                Icons.flashlight_on_outlined,
                color: C.ink,
                size: 42,
              ),
              const SizedBox(height: 8),
              labelText(
                'YOUR TARGET',
                color: C.ink,
                weight: FontWeight.w800,
              ),
              const SizedBox(height: 4),
              heading(
                '$targetLight%',
                size: 36,
                color: C.ink,
              ),
              const SizedBox(height: 8),
              if (!lightLocked) ...[
                // Flashlight brightness slider
                Slider(
                  min: 1,
                  max: 100,
                  divisions: 99,
                  value: flashlightPercent,
                  onChanged: flashlightReady ? updateFlashlight : null,
                  activeColor: C.ink,
                ),

                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Dimmer'),
                    Text('Brighter'),
                  ],
                ),

                const SizedBox(height: 10),

                labelText(
                  'Slide to adjust the flashlight. '
                  'Your selected percentage is hidden.',
                  size: 14,
                  color: C.ink,
                  align: TextAlign.center,
                ),

                const SizedBox(height: 8),

                labelText(
                  FlashlightController.isSimulation
                      ? 'Simulated flashlight (Android)'
                      : 'Real iPhone flashlight',
                  color: C.ink,
                  size: 12,
                ),
              ] else
                heading(
                  'Locked In!',
                  size: 24,
                  color: C.ink,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyTargets {
  final double direction;
  final double tilt;
  final int light;

  const _DailyTargets({
    required this.direction,
    required this.tilt,
    required this.light,
  });

  factory _DailyTargets.forDateKey(String dateKey) {
    var hash = 2166136261;
    for (final codeUnit in dateKey.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 16777619) & 0x7fffffff;
    }

    final rng = math.Random(hash);

    final direction = rng.nextInt(360).toDouble();

    final tiltMagnitude = 15 + rng.nextInt(46);
    final tiltSign = rng.nextBool() ? -1.0 : 1.0;
    final tilt = tiltSign * tiltMagnitude.toDouble();

    final light = 10 + rng.nextInt(81); // 10% to 90%, seeded per day

    return _DailyTargets(
      direction: direction,
      tilt: tilt,
      light: light,
    );
  }
}
