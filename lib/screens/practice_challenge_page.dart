import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/flashlight_controller.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:flutter_compass/flutter_compass.dart';

import '../models/sensor_kind.dart';

class PracticeChallengePage extends StatefulWidget {
  final SensorKind kind;

  const PracticeChallengePage({
    super.key,
    required this.kind,
  });

  @override
  State<PracticeChallengePage> createState() => _PracticeChallengePageState();
}

class _PracticeChallengePageState extends State<PracticeChallengePage> {
  final math.Random random = math.Random();

  StreamSubscription<CompassEvent>? compassSubscription;
  StreamSubscription<AccelerometerEvent>? tiltSubscription;
  final FlashlightController _flashlight = FlashlightController();
  double flashlightPercent = 50;
  bool flashlightReady = false;

  double? currentReading;
  double? startingHeading;
  double? lockedReading;
  String? sensorError;

  late double target;

  bool directionReady = false;
  bool isPhoneFlat = false;
  bool tiltReady = false;
  bool isLocked = false;

  bool get isDirection => widget.kind == SensorKind.direction;

  bool get isTilt => widget.kind == SensorKind.tilt;

  bool get isLight => widget.kind == SensorKind.light;

  @override
  void initState() {
    super.initState();
    target = generateTarget();
    startSensor();
  }

  double generateTarget() {
    switch (widget.kind) {
      case SensorKind.direction:
        return (random.nextInt(72) * 5).toDouble();

      case SensorKind.tilt:
        return (15 + random.nextInt(61)).toDouble();

      case SensorKind.light:
        return (20 + random.nextInt(71)).toDouble();
    }
  }

  double angularDifference(double first, double second) {
    final difference = (first - second).abs() % 360;
    return math.min(difference, 360 - difference);
  }

  String cardinalDirection(double degrees) {
    final heading = (degrees % 360 + 360) % 360;

    const directions = [
      'North',
      'East',
      'South',
      'West',
    ];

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

  void updateReading(double value) {
    if (!mounted || isLocked) return;

    setState(() {
      currentReading = value;
    });
  }

  void startSensor() {
    if (isDirection) {
      // Check whether the phone is flat.
      tiltSubscription = accelerometerEventStream().listen(
        (event) {
          if (!mounted || isLocked) return;

          final tilt = math.atan2(
                math.sqrt(
                  event.x * event.x + event.y * event.y,
                ),
                event.z,
              ) *
              180 /
              math.pi;

          final flat = tilt <= 25;

          if (isPhoneFlat != flat) {
            setState(() {
              isPhoneFlat = flat;
              currentReading = null;
            });
          }
        },
        onError: handleSensorError,
      );

      // Read the heading only while the phone is flat.
      compassSubscription = FlutterCompass.events?.listen(
        (event) {
          if (!mounted || !isPhoneFlat || isLocked) return;

          final heading = event.heading;

          if (heading == null || !heading.isFinite) return;

          updateReading((heading + 360) % 360);
        },
        onError: handleSensorError,
      );
    } else if (isTilt) {
      tiltSubscription = accelerometerEventStream().listen(
        (event) {
          final angle = math.atan2(event.y, event.z) * 180 / math.pi;

          updateReading(angle.abs());
        },
        onError: handleSensorError,
      );
    } else {
      startFlashlight();
    }
  }

  Future<void> startFlashlight() async {
    if (!isLight) return;
    setState(() {
      flashlightPercent = 50;
      currentReading = 50;
      flashlightReady = false;
      sensorError = null;
    });
    try {
      await _flashlight.setBrightness(50);
      if (!mounted || !isLight || isLocked) return;
      setState(() => flashlightReady = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => sensorError = 'Flashlight unavailable: $error');
    }
  }

  void changeFlashlight(double value) {
    if (!isLight || isLocked || !flashlightReady) return;
    setState(() {
      flashlightPercent = value;
      currentReading = value;
    });
    _flashlight.setBrightness(value).catchError((Object error) {
      if (!mounted) return;
      setState(() {
        flashlightReady = false;
        sensorError = 'Flashlight unavailable: $error';
      });
    });
  }

  void handleSensorError(Object error) {
    if (!mounted) return;

    setState(() {
      sensorError = error.toString();
    });
  }

  void confirmDirectionReady() {
    if (!isDirection ||
        !isPhoneFlat ||
        currentReading == null ||
        directionReady ||
        isLocked) {
      return;
    }

    double newTarget = target;

    // Ensure the target is at least 30 degrees away.
    while (angularDifference(
          currentReading!,
          newTarget,
        ) <
        30) {
      newTarget = generateTarget();
    }

    setState(() {
      startingHeading = currentReading;
      target = newTarget;
      directionReady = true;
    });
  }

  void confirmTiltReady() {
    if (!isTilt || currentReading == null || currentReading! > 5 || isLocked) {
      return;
    }

    setState(() {
      tiltReady = true;
    });
  }

  void lockItIn() {
    if (currentReading == null || isLocked) return;

    if (isDirection && (!directionReady || !isPhoneFlat)) {
      return;
    }

    if (isTilt && !tiltReady) return;
    if (isLight && !flashlightReady) return;

    setState(() {
      lockedReading = currentReading;
      isLocked = true;
    });
    if (isLight) {
      _flashlight.turnOff().catchError((Object error) {
        debugPrint('Failed to turn off flashlight: $error');
      });
    }
  }

  double get error {
    if (lockedReading == null) return 0;

    if (isDirection) {
      return angularDifference(lockedReading!, target);
    }

    return (lockedReading! - target).abs();
  }

  void tryAgain() {
    final oldTarget = target;
    double newTarget = generateTarget();

    while (newTarget == oldTarget) {
      newTarget = generateTarget();
    }

    setState(() {
      target = newTarget;
      lockedReading = null;
      isLocked = false;
      tiltReady = false;
      directionReady = false;
      startingHeading = null;
      sensorError = null;

      if (isDirection) {
        currentReading = null;
        isPhoneFlat = false;
      }
    });
    if (isLight) startFlashlight();
  }

  String get taskTitle {
    if (isDirection) return 'Direction Practice';
    if (isTilt) return 'Tilt Practice';
    return 'Flashlight Practice';
  }

  String get unit => isLight ? '%' : '°';

  String formatValue(double value) {
    if (isLight) {
      return '${value.toStringAsFixed(0)}%';
    }

    return '${value.toStringAsFixed(1)}°';
  }

  String get directionFeedback {
    if (error <= 5) return 'Great accuracy!';
    if (error <= 15) return 'So close!';
    return 'Nice try!';
  }

  @override
  void dispose() {
    compassSubscription?.cancel();
    tiltSubscription?.cancel();
    if (isLight) {
      _flashlight.turnOff().catchError((Object error) {
        debugPrint('Failed to turn off flashlight: $error');
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool needsFlatStart =
        (isTilt && !tiltReady) || (isDirection && !directionReady);

    final bool canLock = currentReading != null &&
        !isLocked &&
        (!isTilt || tiltReady) &&
        (!isDirection || (directionReady && isPhoneFlat)) &&
        (!isLight || flashlightReady);

    final bool canConfirmReady = isDirection
        ? isPhoneFlat && currentReading != null
        : currentReading != null && currentReading! <= 5;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFBF7),
      appBar: AppBar(
        title: Text(taskTitle),
        backgroundColor: const Color(0xFFFFFBF7),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'PRACTICE MODE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade600,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                needsFlatStart
                    ? 'Set Your Starting Position'
                    : 'Match the Target!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                needsFlatStart
                    ? 'Place your phone flat, screen facing up.'
                    : isDirection
                        ? 'Keep your phone flat and rotate toward '
                            'the target without seeing your live heading.'
                        : isLight
                            ? 'Adjust the flashlight without seeing your selected percentage.'
                            : 'Make your best guess without seeing '
                                'your live sensor reading.',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 30),

              Container(
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: isDirection
                      ? const Color(0xFF8B70A3)
                      : isTilt
                          ? const Color(0xFFFFD6DF)
                          : const Color(0xFFE5F2BB),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isDirection
                          ? Icons.explore_outlined
                          : isTilt
                              ? Icons.screen_rotation_outlined
                              : Icons.flashlight_on_outlined,
                      size: 65,
                      color: isDirection ? Colors.white : Colors.black87,
                    ),

                    const SizedBox(height: 24),

                    // DIRECTION PRACTICE
                    if (isDirection) ...[
                      const Text(
                        'STARTING DIRECTION',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white70,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        startingHeading == null
                            ? 'Not started yet'
                            : cardinalDirection(startingHeading!),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),

                      const SizedBox(height: 28),

                      const Text(
                        'YOUR TARGET',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white70,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        directionReady
                            ? cardinalDirection(target)
                            : 'Press Ready to reveal',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),

                      if (isLocked && lockedReading != null) ...[
                        const SizedBox(height: 28),
                        const Text(
                          'YOUR LOCKED DIRECTION',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          cardinalDirection(lockedReading!),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],

                      // TILT PREPARATION
                    ] else if (needsFlatStart) ...[
                      const Text(
                        'START AT',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 10),

                      const Text(
                        '0° — Flat',
                        style: TextStyle(
                          fontSize: 35,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 15),

                      Text(
                        currentReading != null && currentReading! <= 5
                            ? 'Phone is flat! You are ready.'
                            : 'Adjust your phone until it is flat.',
                        textAlign: TextAlign.center,
                      ),

                      // TILT AND LIGHT TARGETS
                    ] else ...[
                      const Text(
                        'YOUR TARGET',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${target.toStringAsFixed(0)}$unit',
                        style: const TextStyle(
                          fontSize: 45,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      if (isTilt)
                        const Text(
                          'Lift the top edge of your phone.',
                          textAlign: TextAlign.center,
                        ),
                      if (isLight) ...[
                        const SizedBox(height: 8),
                        const Text(
                          'Slide to change the flashlight brightness. Your selected percentage is hidden.',
                          textAlign: TextAlign.center,
                        ),
                        if (!isLocked) ...[
                          const SizedBox(height: 12),
                          Slider(
                            min: 1,
                            max: 100,
                            divisions: 99,
                            value: flashlightPercent,
                            onChanged: flashlightReady ? changeFlashlight : null,
                          ),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [Text('Dimmer'), Text('Brighter')],
                          ),
                        ],
                      ],
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 25),

              if (sensorError != null)
                Text(
                  'Sensor error: $sensorError',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),

              if (!isDirection && currentReading == null && sensorError == null)
                const Text(
                  'Waiting for sensor...',
                  textAlign: TextAlign.center,
                ),

              // PREPARATION STAGE
              if (!isLocked && needsFlatStart) ...[
                if (isDirection) ...[
                  Text(
                    !isPhoneFlat
                        ? 'Hold your phone flat.'
                        : currentReading == null
                            ? 'Waiting for compass sensor...'
                            : "Your phone is flat. Press I'm Ready!",
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 15),
                ],

                ElevatedButton(
                  onPressed: canConfirmReady
                      ? (isDirection ? confirmDirectionReady : confirmTiltReady)
                      : null,
                  child: const Text("I'm Ready"),
                ),

                // ATTEMPT STAGE
              ] else if (!isLocked) ...[
                Text(
                  isDirection
                      ? !isPhoneFlat
                          ? 'Keep your phone flat to continue.'
                          : currentReading == null
                              ? 'Waiting for compass sensor...'
                              : 'Rotate toward your target direction!\n'
                                  'Your current angle is hidden.'
                      : 'Your live measurement is hidden.',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 15),

                ElevatedButton(
                  onPressed: canLock ? lockItIn : null,
                  child: const Text('Lock It In'),
                ),

                // RESULT STAGE
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: isDirection ? const Color(0xFFE9D9F4) : Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      if (isDirection) ...[
                        Text(
                          '${error.toStringAsFixed(1)}° off target',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          directionFeedback,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'YOUR RESULT',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          formatValue(lockedReading!),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${formatValue(error)} off target',
                          style: const TextStyle(fontSize: 18),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: tryAgain,
                  child: const Text(
                    'Try Again — New Target',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
