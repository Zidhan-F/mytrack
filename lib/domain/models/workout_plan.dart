import 'sport.dart';

/// Target pace or distance/time goal used by the live Virtual Pacer.
class PaceTarget {
  const PaceTarget({required this.secondsPerUnit, required this.unitMeters, this.targetDistanceMeters});

  /// Target pace in seconds per unit (e.g. 330 = 5:30 /km).
  final double secondsPerUnit;
  final double unitMeters;

  /// Optional target total distance (e.g. 5000 m for a 5K pace goal).
  final double? targetDistanceMeters;

  /// Creates a pace target from a distance and goal finish time.
  factory PaceTarget.fromGoal({
    required double distanceMeters,
    required int targetSeconds,
    required double unitMeters,
  }) => PaceTarget(
    secondsPerUnit: targetSeconds / (distanceMeters / unitMeters),
    unitMeters: unitMeters,
    targetDistanceMeters: distanceMeters,
  );

  /// Evaluates current progress against the target pace.
  ///
  /// Returns `null` before the athlete has moved at least 50 m.
  PacerStatus? evaluate(double distanceMeters, int activeSeconds) {
    if (distanceMeters < 50 || activeSeconds <= 0 || secondsPerUnit <= 0) return null;
    final expectedSeconds = (distanceMeters / unitMeters) * secondsPerUnit;
    // Negative = ahead of target (faster); positive = behind target (slower).
    final deltaSeconds = (activeSeconds - expectedSeconds).round();
    final projectedFinish = targetDistanceMeters == null
        ? null
        : ((targetDistanceMeters! / distanceMeters) * activeSeconds).round();
    return PacerStatus(
      deltaSeconds: deltaSeconds,
      expectedSeconds: expectedSeconds.round(),
      projectedFinishSeconds: projectedFinish,
    );
  }
}

class PacerStatus {
  const PacerStatus({required this.deltaSeconds, required this.expectedSeconds, this.projectedFinishSeconds});

  /// `<= 0` means on or ahead of target pace; `> 0` means behind target.
  final int deltaSeconds;
  final int expectedSeconds;
  final int? projectedFinishSeconds;

  bool get onOrAhead => deltaSeconds <= 0;
  int get absDelta => deltaSeconds.abs();
}

enum IntervalKind {
  warmup('warmup', 'Pemanasan'),
  work('work', 'Cepat'),
  recovery('recovery', 'Istirahat'),
  cooldown('cooldown', 'Pendinginan');

  const IntervalKind(this.id, this.label);
  final String id;
  final String label;

  static IntervalKind fromId(String? id) =>
      IntervalKind.values.firstWhere((k) => k.id == id, orElse: () => IntervalKind.work);
}

enum IntervalMeasure {
  duration('duration', 'Waktu'),
  distance('distance', 'Jarak');

  const IntervalMeasure(this.id, this.label);
  final String id;
  final String label;

  static IntervalMeasure fromId(String? id) =>
      IntervalMeasure.values.firstWhere((m) => m.id == id, orElse: () => IntervalMeasure.duration);
}

/// One phase inside a structured interval workout.
class IntervalStep {
  const IntervalStep({required this.kind, required this.measure, required this.targetValue, this.label});

  final IntervalKind kind;
  final IntervalMeasure measure;

  /// Seconds when [measure] is [IntervalMeasure.duration], or metres when
  /// [IntervalMeasure.distance].
  final double targetValue;
  final String? label;

  String get displayLabel => (label != null && label!.trim().isNotEmpty) ? label!.trim() : kind.label;

  Map<String, Object?> toJson() => {
    'kind': kind.id,
    'measure': measure.id,
    'target': targetValue,
    if (label != null && label!.isNotEmpty) 'label': label,
  };

  factory IntervalStep.fromJson(Map<String, Object?> j) => IntervalStep(
    kind: IntervalKind.fromId(j['kind'] as String?),
    measure: IntervalMeasure.fromId(j['measure'] as String?),
    targetValue: (j['target']! as num).toDouble(),
    label: j['label'] as String?,
  );
}

/// A structured multi-step workout (built-in or saved locally in SQLite).
class IntervalWorkout {
  const IntervalWorkout({
    this.id,
    required this.name,
    required this.sport,
    required this.steps,
    this.builtIn = false,
    this.createdAt,
  });

  final int? id;
  final String name;
  final Sport sport;
  final List<IntervalStep> steps;
  final bool builtIn;
  final DateTime? createdAt;

  /// Builds a classic repeat workout: optional warmup + N×(work + recovery) + cooldown.
  factory IntervalWorkout.repeats({
    int? id,
    required String name,
    required Sport sport,
    required int repeats,
    required IntervalMeasure measure,
    required double workValue,
    required double recoveryValue,
    int warmupSeconds = 0,
    int cooldownSeconds = 0,
    bool builtIn = false,
    DateTime? createdAt,
  }) {
    final steps = <IntervalStep>[
      if (warmupSeconds > 0)
        IntervalStep(
          kind: IntervalKind.warmup,
          measure: IntervalMeasure.duration,
          targetValue: warmupSeconds.toDouble(),
        ),
      for (var i = 0; i < repeats; i++) ...[
        IntervalStep(
          kind: IntervalKind.work,
          measure: measure,
          targetValue: workValue,
          label: 'Cepat ${i + 1}/$repeats',
        ),
        if (recoveryValue > 0 && i < repeats - 1)
          IntervalStep(kind: IntervalKind.recovery, measure: measure, targetValue: recoveryValue),
      ],
      if (cooldownSeconds > 0)
        IntervalStep(
          kind: IntervalKind.cooldown,
          measure: IntervalMeasure.duration,
          targetValue: cooldownSeconds.toDouble(),
        ),
    ];
    return IntervalWorkout(id: id, name: name, sport: sport, steps: steps, builtIn: builtIn, createdAt: createdAt);
  }

  /// Ready-to-use local interval templates.
  static List<IntervalWorkout> builtInPresets() => [
    IntervalWorkout.repeats(
      name: 'Interval 400 m (6×)',
      sport: Sport.run,
      repeats: 6,
      measure: IntervalMeasure.distance,
      workValue: 400,
      recoveryValue: 200,
      warmupSeconds: 300,
      cooldownSeconds: 300,
      builtIn: true,
    ),
    IntervalWorkout.repeats(
      name: 'HIIT 1 Menit (8×)',
      sport: Sport.run,
      repeats: 8,
      measure: IntervalMeasure.duration,
      workValue: 60,
      recoveryValue: 60,
      warmupSeconds: 180,
      cooldownSeconds: 180,
      builtIn: true,
    ),
    IntervalWorkout.repeats(
      name: 'Fartlek 2/1 Menit (6×)',
      sport: Sport.run,
      repeats: 6,
      measure: IntervalMeasure.duration,
      workValue: 120,
      recoveryValue: 60,
      warmupSeconds: 300,
      builtIn: true,
    ),
    IntervalWorkout.repeats(
      name: 'Sprint Sepeda 1 km (5×)',
      sport: Sport.ride,
      repeats: 5,
      measure: IntervalMeasure.distance,
      workValue: 1000,
      recoveryValue: 500,
      warmupSeconds: 300,
      cooldownSeconds: 300,
      builtIn: true,
    ),
  ];
}

/// Snapshot of a manual lap tapped during recording.
class ManualLap {
  const ManualLap({
    required this.index,
    required this.elapsedSeconds,
    required this.distanceMeters,
    required this.lapSeconds,
    required this.lapDistanceMeters,
  });

  final int index;
  final int elapsedSeconds;
  final double distanceMeters;
  final int lapSeconds;
  final double lapDistanceMeters;
}
