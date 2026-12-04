import 'dart:math' as math;

import '../models/workout_plan.dart';
import 'audio_cues.dart';

/// Current state of an active structured interval workout.
class IntervalProgress {
  const IntervalProgress({
    required this.stepIndex,
    required this.totalSteps,
    required this.step,
    required this.remainingValue,
    required this.fraction,
    required this.completed,
  });

  final int stepIndex;
  final int totalSteps;
  final IntervalStep step;

  /// Remaining seconds (duration step) or metres (distance step).
  final double remainingValue;
  final double fraction;
  final bool completed;
}

/// Pure state machine advancing through an [IntervalWorkout] as active time
/// and distance accumulate, emitting Indonesian voice cues on step transitions.
class IntervalEngine {
  IntervalEngine(this.workout) : assert(workout.steps.isNotEmpty);

  final IntervalWorkout workout;

  int _stepIndex = 0;
  double _stepStartDistance = 0;
  int _stepStartSeconds = 0;
  bool _completed = false;
  bool _announcedFirst = false;

  bool get completed => _completed;
  int get stepIndex => _stepIndex;

  /// Initial voice cue spoken right when the workout starts.
  String startCue() {
    _announcedFirst = true;
    return _cueFor(workout.steps.first);
  }

  /// Advances the workout to `(distanceMeters, activeSeconds)` and returns the
  /// updated progress plus an optional voice cue if a step changed or finished.
  ({IntervalProgress progress, String? cue}) update(double distanceMeters, int activeSeconds) {
    if (_completed) {
      final last = workout.steps.last;
      return (
        progress: IntervalProgress(
          stepIndex: workout.steps.length - 1,
          totalSteps: workout.steps.length,
          step: last,
          remainingValue: 0,
          fraction: 1,
          completed: true,
        ),
        cue: null,
      );
    }

    String? cue;
    if (!_announcedFirst) {
      _announcedFirst = true;
      cue = _cueFor(workout.steps[_stepIndex]);
    }

    while (!_completed) {
      final step = workout.steps[_stepIndex];
      final done = _elapsedInStep(step, distanceMeters, activeSeconds);
      if (done < step.targetValue) {
        final remaining = math.max(0.0, step.targetValue - done);
        final fraction = step.targetValue <= 0 ? 1.0 : (done / step.targetValue).clamp(0.0, 1.0);
        return (
          progress: IntervalProgress(
            stepIndex: _stepIndex,
            totalSteps: workout.steps.length,
            step: step,
            remainingValue: remaining,
            fraction: fraction,
            completed: false,
          ),
          cue: cue,
        );
      }
      // Step finished — advance cleanly, preserving exact boundary.
      if (_stepIndex + 1 >= workout.steps.length) {
        _completed = true;
        cue = 'Latihan interval selesai. Kerja bagus.';
        return (
          progress: IntervalProgress(
            stepIndex: _stepIndex,
            totalSteps: workout.steps.length,
            step: step,
            remainingValue: 0,
            fraction: 1,
            completed: true,
          ),
          cue: cue,
        );
      }
      _stepIndex++;
      _stepStartDistance = distanceMeters;
      _stepStartSeconds = activeSeconds;
      cue = _cueFor(workout.steps[_stepIndex]);
    }

    // Unreachable, satisfies analyzer.
    final last = workout.steps.last;
    return (
      progress: IntervalProgress(
        stepIndex: workout.steps.length - 1,
        totalSteps: workout.steps.length,
        step: last,
        remainingValue: 0,
        fraction: 1,
        completed: true,
      ),
      cue: cue,
    );
  }

  /// Advances manually to the next step (e.g. if the athlete taps skip).
  String? skipStep(double distanceMeters, int activeSeconds) {
    if (_completed) return null;
    if (_stepIndex + 1 >= workout.steps.length) {
      _completed = true;
      return 'Latihan interval selesai.';
    }
    _stepIndex++;
    _stepStartDistance = distanceMeters;
    _stepStartSeconds = activeSeconds;
    return _cueFor(workout.steps[_stepIndex]);
  }

  double _elapsedInStep(IntervalStep step, double distanceMeters, int activeSeconds) => switch (step.measure) {
    IntervalMeasure.duration => math.max(0, activeSeconds - _stepStartSeconds).toDouble(),
    IntervalMeasure.distance => math.max(0, distanceMeters - _stepStartDistance),
  };

  static String _cueFor(IntervalStep step) {
    final target = switch (step.measure) {
      IntervalMeasure.duration => spokenDuration(step.targetValue.round()),
      IntervalMeasure.distance =>
        step.targetValue >= 1000 && step.targetValue % 1000 == 0
            ? '${(step.targetValue / 1000).round()} kilometer'
            : '${step.targetValue.round()} meter',
    };
    return '${step.displayLabel}. $target.';
  }
}
