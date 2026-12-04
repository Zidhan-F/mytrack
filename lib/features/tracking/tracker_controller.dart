import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../data/repositories/activity_repository.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/saved_route.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/models/workout_plan.dart';
import '../../domain/services/audio_cues.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/interval_engine.dart';
import '../../domain/services/metrics.dart';
import 'location_service.dart';
import 'voice_coach.dart';

enum TrackerPhase { idle, recording, paused, review }

enum GpsStatus {
  unknown,
  checking,
  ready,
  searching,
  weak,
  good,
  lost,
  serviceDisabled,
  denied,
  deniedForever,
  error;

  bool get isProblem => this == serviceDisabled || this == denied || this == deniedForever || this == error;
}

/// Filter thresholds. Defaults are starting points to refine in field tests.
class TrackerConfig {
  const TrackerConfig({
    this.maxAccuracyMeters = 30,
    this.minMoveMeters = 3,
    this.gapThreshold = const Duration(seconds: 30),
    this.lostAfter = const Duration(seconds: 15),
    this.autoPauseAfter = const Duration(seconds: 10),
    this.autoResumeMeters = 8,
    this.spikeStreakForNewSegment = 5,
    this.flushEveryPoints = 10,
    this.flushEvery = const Duration(seconds: 15),
  });

  /// Fixes less accurate than this are ignored.
  final double maxAccuracyMeters;

  /// Movement below this is treated as standing still (GPS jitter).
  final double minMoveMeters;

  /// No fix for this long starts a new segment: gaps are shown, not invented.
  final Duration gapThreshold;
  final Duration lostAfter;
  final Duration autoPauseAfter;
  final double autoResumeMeters;

  /// After this many consecutive implausible jumps the position is trusted
  /// again, starting a new segment instead of rejecting fixes forever.
  final int spikeStreakForNewSegment;
  final int flushEveryPoints;
  final Duration flushEvery;
}

/// Recording state machine:
/// `idle → recording ⇄ paused → review → (saved | discarded) → idle`.
///
/// Every session is checkpointed to SQLite while recording, so it survives
/// the app being killed and is offered for recovery on the next launch.
class TrackerController extends ChangeNotifier {
  TrackerController({
    required this._location,
    required this._repository,
    DateTime Function()? clock,
    this.config = const TrackerConfig(),
    this._enableTicker = true,
    this._voice,
  }) : _clock = clock ?? DateTime.now;

  final LocationService _location;
  final ActivityRepository _repository;
  final DateTime Function() _clock;
  final bool _enableTicker;
  final TrackerConfig config;
  final VoiceCoach? _voice;

  TrackerPhase _phase = TrackerPhase.idle;
  Sport _sport = Sport.run;
  GpsStatus _gps = GpsStatus.unknown;
  double? _gpsAccuracy;
  LocationFix? _lastFix;
  DateTime? _startedAt;
  final List<TrackPoint> _points = [];
  final List<TrackPoint> _unsaved = [];
  double _distance = 0;
  int _segment = 0;
  int? _sessionId;
  bool _busy = false;
  bool _autoPaused = false;
  bool _autoPauseEnabled = false;
  String? _notice;
  int _revision = 0;
  SavedRoute? _route;
  PaceTarget? _paceTarget;
  IntervalWorkout? _intervalWorkout;
  IntervalEngine? _intervalEngine;
  IntervalProgress? _intervalProgress;
  final List<ManualLap> _laps = [];
  bool _voiceEnabled = false;
  double _cueUnitMeters = 1000;
  String _cueUnitName = 'kilometer';
  AudioCuePlanner? _cues;

  Duration _accumulated = Duration.zero;
  DateTime? _runningSince;
  DateTime? _lastFixAt;
  DateTime _lastMoveAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastFlushAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _spikeStreak = 0;

  StreamSubscription<LocationFix>? _subscription;
  Timer? _ticker;
  Future<void> _writes = Future.value();
  bool _disposed = false;

  int? _elevationRevision;
  double? _elevationCache;

  // ---- Read-only state ----------------------------------------------------

  TrackerPhase get phase => _phase;
  Sport get sport => _sport;
  GpsStatus get gps => _gps;
  double? get gpsAccuracy => _gpsAccuracy;
  LocationFix? get lastFix => _lastFix;
  DateTime? get startedAt => _startedAt;
  UnmodifiableListView<TrackPoint> get points => UnmodifiableListView(_points);
  double get distanceMeters => _distance;
  int get segment => _segment;
  int? get sessionId => _sessionId;
  bool get busy => _busy;
  bool get autoPaused => _autoPaused;
  bool get autoPauseEnabled => _autoPauseEnabled;
  bool get voiceEnabled => _voiceEnabled;

  /// Route shown as a guide line while recording, chosen before starting.
  SavedRoute? get route => _route;

  /// Optional Virtual Pacer target chosen before starting.
  PaceTarget? get paceTarget => _paceTarget;
  PacerStatus? get pacerStatus => _paceTarget?.evaluate(_distance, activeSeconds);

  /// Optional structured interval workout chosen before starting.
  IntervalWorkout? get intervalWorkout => _intervalWorkout;
  IntervalProgress? get intervalProgress => _intervalProgress;

  /// Manual laps recorded during the active session.
  UnmodifiableListView<ManualLap> get laps => UnmodifiableListView(_laps);

  /// Whether real-time timers are enabled (false in unit/widget tests).
  bool get tickerEnabled => _enableTicker;

  /// One-off message for the user (e.g. a recovered session).
  String? get notice => _notice;

  /// Increments whenever [points] change; cheap change detection for maps.
  int get revision => _revision;

  bool get isActive => _phase == TrackerPhase.recording || _phase == TrackerPhase.paused;

  int get activeSeconds {
    final running = _runningSince == null ? Duration.zero : _clock().difference(_runningSince!);
    return (_accumulated + running).inSeconds;
  }

  /// Estimated climb of the current session (cached per [revision]).
  double? get elevationGain {
    if (_elevationRevision != _revision) {
      _elevationRevision = _revision;
      _elevationCache = computeElevationGain(_points);
    }
    return _elevationCache;
  }

  // ---- Commands -----------------------------------------------------------

  set autoPauseEnabled(bool value) {
    if (_autoPauseEnabled == value) return;
    _autoPauseEnabled = value;
    if (!value && _autoPaused) _autoResume(_clock());
    _emit();
  }

  /// Audio cues every [unitMeters] (km or mile), plus pause/resume.
  void configureVoice({required bool enabled, required double unitMeters, required String unitName}) {
    final changed = enabled != _voiceEnabled;
    final unitChanged = unitMeters != _cueUnitMeters;
    _voiceEnabled = enabled;
    _cueUnitMeters = unitMeters;
    _cueUnitName = unitName;
    if (isActive && unitChanged) _cues = _newPlanner();
    if (changed) _emit();
  }

  /// Mutes or unmutes audio cues for this session (the live screen toggle).
  void toggleVoice() {
    _voiceEnabled = !_voiceEnabled;
    _emit();
  }

  /// Picks a saved route to follow (or none); also switches to its sport.
  void selectRoute(SavedRoute? route) {
    if (_phase != TrackerPhase.idle) return;
    _route = route;
    if (route != null) _sport = route.sport;
    _emit();
  }

  /// Sets or clears the Virtual Pacer target before recording starts.
  void setPaceTarget(PaceTarget? target) {
    if (_phase != TrackerPhase.idle) return;
    _paceTarget = target;
    _emit();
  }

  /// Selects or clears a structured interval workout before recording starts.
  void selectInterval(IntervalWorkout? workout) {
    if (_phase != TrackerPhase.idle) return;
    _intervalWorkout = workout;
    if (workout != null) _sport = workout.sport;
    _emit();
  }

  /// Advances manually to the next interval phase during an active workout.
  void skipIntervalStep() {
    final engine = _intervalEngine;
    if (!isActive || engine == null) return;
    final cue = engine.skipStep(_distance, activeSeconds);
    final updated = engine.update(_distance, activeSeconds);
    _intervalProgress = updated.progress;
    if (cue != null) _speak(cue);
    _emit();
  }

  /// Records a manual lap split at the current active time and distance.
  ManualLap? recordLap() {
    if (!isActive) return null;
    final sec = activeSeconds;
    final dist = _distance;
    final prevSec = _laps.isEmpty ? 0 : _laps.last.elapsedSeconds;
    final prevDist = _laps.isEmpty ? 0.0 : _laps.last.distanceMeters;
    final lap = ManualLap(
      index: _laps.length + 1,
      elapsedSeconds: sec,
      distanceMeters: dist,
      lapSeconds: math.max(0, sec - prevSec),
      lapDistanceMeters: math.max(0.0, dist - prevDist),
    );
    _laps.add(lap);
    _speak('Lap ${lap.index}. Waktu ${spokenDuration(lap.lapSeconds)}.');
    _emit();
    return lap;
  }

  /// Speaks a short phrase through the configured voice coach (e.g. countdown).
  void speakCue(String text) => _speak(text);

  AudioCuePlanner _newPlanner() => AudioCuePlanner(
    unitMeters: _cueUnitMeters,
    unitName: _cueUnitName,
    sport: _sport,
    alreadyAnnounced: (_distance / _cueUnitMeters).floor(),
  );

  void _speak(String text) {
    final voice = _voice;
    if (!_voiceEnabled || voice == null) return;
    unawaited(voice.speak(text).catchError((Object e) => debugPrint('MY TRACK voice failed: $e')));
  }

  void selectSport(Sport sport) {
    if (_phase != TrackerPhase.idle || sport == _sport) return;
    _sport = sport;
    _emit();
  }

  void clearNotice() {
    if (_notice == null) return;
    _notice = null;
    _emit();
  }

  /// Loads an unfinished session left behind by a crash or force close.
  Future<bool> restore() async {
    if (_phase != TrackerPhase.idle) return false;
    final session = await _repository.findInProgress();
    if (session == null) return false;
    final storedSegment = await _repository.currentSegment(session.id!);
    _points
      ..clear()
      ..addAll(session.points);
    _sessionId = session.id;
    _sport = session.sport;
    _startedAt = session.startedAt;
    _distance = totalDistance(_points);
    _segment = math.max(storedSegment, _points.isEmpty ? 0 : _points.last.segment);
    final lastElapsed = _points.isEmpty ? 0 : _points.last.elapsedSeconds;
    _accumulated = Duration(seconds: math.max(session.activeSeconds, lastElapsed));
    _runningSince = null;
    _phase = TrackerPhase.paused;
    _cues = _newPlanner();
    _notice = 'Sesi yang belum selesai berhasil dipulihkan. Lanjutkan atau selesaikan aktivitas.';
    _revision++;
    _emit();
    return true;
  }

  /// Checks permission and gets one fix before starting.
  /// Refreshes [gps]. With [prompt] false it never shows the system
  /// permission dialog: use that for automatic checks (opening the tab,
  /// returning from system settings) and keep prompts for explicit actions.
  Future<void> checkGps({bool prompt = true}) async {
    if (_busy) return;
    _gps = GpsStatus.checking;
    _emit();
    final access = await _safeAccess(prompt: prompt);
    if (access != LocationAccess.granted) {
      _gps = _statusFor(access);
      _emit();
      return;
    }
    try {
      final fix = await _location.currentFix();
      _lastFix = fix;
      _gpsAccuracy = fix.accuracy;
      _gps = fix.accuracy <= config.maxAccuracyMeters ? GpsStatus.ready : GpsStatus.weak;
    } catch (_) {
      _gps = GpsStatus.searching;
    }
    _emit();
  }

  Future<bool> start() async {
    if (_busy || _phase != TrackerPhase.idle) return false;
    _busy = true;
    _notice = null;
    _emit();
    try {
      final access = await _safeAccess(prompt: true);
      if (access != LocationAccess.granted) {
        _gps = _statusFor(access);
        return false;
      }
      final now = _clock();
      _resetSession();
      _startedAt = now;
      _sessionId = await _repository.createSession(_sport, now);
      _phase = TrackerPhase.recording;
      _cues = _newPlanner();
      if (_intervalWorkout != null && _intervalWorkout!.steps.isNotEmpty) {
        _intervalEngine = IntervalEngine(_intervalWorkout!);
        final initial = _intervalEngine!.update(0, 0);
        _intervalProgress = initial.progress;
        _speak(initial.cue ?? 'Mulai merekam.');
      } else {
        _speak('Mulai merekam.');
      }
      _runningSince = now;
      _lastMoveAt = now;
      _lastFlushAt = now;
      _gps = GpsStatus.searching;
      _listen();
      _startTicker();
      return true;
    } catch (e) {
      await _stopListening();
      _phase = TrackerPhase.idle;
      _gps = GpsStatus.error;
      _notice = 'Gagal memulai perekaman: $e';
      return false;
    } finally {
      _busy = false;
      _emit();
    }
  }

  Future<void> pause() async {
    if (_phase != TrackerPhase.recording) return;
    _stopClock();
    _autoPaused = false;
    _phase = TrackerPhase.paused;
    _stopTicker();
    await _stopListening();
    _flush();
    _speak('Aktivitas dijeda.');
    _emit();
  }

  Future<void> resume() async {
    if (_busy || _phase != TrackerPhase.paused) return;
    _busy = true;
    _notice = null;
    _emit();
    try {
      final access = await _safeAccess(prompt: true);
      if (access != LocationAccess.granted) {
        _gps = _statusFor(access);
        return;
      }
      final now = _clock();
      // Never join the route across a pause.
      if (_points.isNotEmpty && _points.last.segment == _segment) _segment++;
      _phase = TrackerPhase.recording;
      _runningSince = now;
      _lastMoveAt = now;
      _lastFixAt = null;
      _spikeStreak = 0;
      _gps = GpsStatus.searching;
      _listen();
      _startTicker();
      _flush();
      _speak('Aktivitas dilanjutkan.');
    } finally {
      _busy = false;
      _emit();
    }
  }

  /// Stops recording and moves to the save/discard step.
  Future<void> finish() async {
    if (_phase == TrackerPhase.recording) await pause();
    if (_phase != TrackerPhase.paused) return;
    _phase = TrackerPhase.review;
    _emit();
  }

  /// From the save screen back to a paused session.
  void backToPaused() {
    if (_phase != TrackerPhase.review) return;
    _phase = TrackerPhase.paused;
    _emit();
  }

  /// Saves the reviewed session; returns the activity id.
  Future<int?> save({
    required String title,
    String notes = '',
    double? weightKg,
    WorkoutType workoutType = WorkoutType.none,
    int? perceivedExertion,
    ActivityMood? mood,
    ActivityWeather? weather,
    int? gearId,
  }) async {
    if (_phase != TrackerPhase.review || _sessionId == null || _busy) return null;
    _busy = true;
    _emit();
    try {
      _flush();
      await _writes;
      final id = _sessionId!;
      final seconds = activeSeconds;
      final metrics = ActivityMetrics.compute(
        points: _points,
        sport: _sport,
        activeSeconds: seconds,
        distanceMeters: _distance,
        weightKg: weightKg,
      );
      await _repository.completeSession(
        id,
        title: title.trim().isEmpty ? _sport.label : title.trim(),
        notes: notes.trim(),
        endedAt: _clock(),
        activeSeconds: seconds,
        distanceMeters: _distance,
        metrics: metrics,
        points: List.of(_points),
        workoutType: workoutType,
        perceivedExertion: perceivedExertion,
        mood: mood,
        weather: weather,
        gearId: gearId,
      );
      _resetSession();
      _route = null;
      _paceTarget = null;
      _intervalWorkout = null;
      _phase = TrackerPhase.idle;
      return id;
    } finally {
      _busy = false;
      _emit();
    }
  }

  Future<void> discard() async {
    if (_phase == TrackerPhase.idle) return;
    final id = _sessionId;
    _stopTicker();
    await _stopListening();
    _unsaved.clear();
    await _writes;
    if (id != null) await _repository.delete(id);
    _resetSession();
    _phase = TrackerPhase.idle;
    _emit();
  }

  /// Completes when all queued checkpoints are written.
  @visibleForTesting
  Future<void> get pendingWrites => _writes;

  // ---- Location handling --------------------------------------------------

  void _listen() {
    _subscription?.cancel();
    _subscription = _location
        .fixes(_sport)
        .listen(
          onFix,
          onError: (Object e) {
            _gps = GpsStatus.error;
            _notice = 'GPS terganggu. Periksa izin dan layanan lokasi.';
            _emit();
          },
        );
  }

  /// Applies MY TRACK's filters to a raw fix. Public for tests.
  @visibleForTesting
  void onFix(LocationFix fix) {
    final now = _clock();
    final previousFixAt = _lastFixAt;
    _lastFixAt = now;
    _lastFix = fix;
    if (_phase != TrackerPhase.recording) return;

    _gpsAccuracy = fix.accuracy;
    if (!fix.accuracy.isFinite || fix.accuracy <= 0 || fix.accuracy > config.maxAccuracyMeters) {
      _gps = GpsStatus.weak;
      _emit();
      return;
    }
    _gps = GpsStatus.good;

    final wasAutoPaused = _autoPaused;
    if (_autoPaused) {
      final last = _points.isEmpty ? null : _points.last;
      final moved = last == null ? 0.0 : haversineMeters(last.latitude, last.longitude, fix.latitude, fix.longitude);
      final fast = (fix.speed ?? 0) >= _sport.autoPauseSpeed * 1.5;
      if (moved < config.autoResumeMeters && !fast) {
        _emit();
        return;
      }
      _autoResume(now);
    }

    // Receivers may go quiet while the athlete stands still; that is not a gap.
    final gap = !wasAutoPaused && previousFixAt != null && now.difference(previousFixAt) > config.gapThreshold;
    if (gap && _points.isNotEmpty && _points.last.segment == _segment) _segment++;

    final candidate = TrackPoint(
      timestamp: now,
      elapsedSeconds: activeSeconds,
      latitude: fix.latitude,
      longitude: fix.longitude,
      accuracy: fix.accuracy,
      altitude: fix.altitude,
      speed: fix.speed,
      segment: _segment,
    );

    if (_points.isEmpty || _points.last.segment != _segment) {
      _accept(candidate, now);
      return;
    }

    final previous = _points.last;
    final d = pointDistance(previous, candidate);
    if (d < config.minMoveMeters) {
      _emit();
      return;
    }
    final dt = candidate.timestamp.difference(previous.timestamp).inMilliseconds / 1000;
    if (dt <= 0 || d / dt > _sport.maxPlausibleSpeed) {
      _spikeStreak++;
      if (_spikeStreak >= config.spikeStreakForNewSegment) {
        // The receiver consistently reports a new place: trust it, but do
        // not invent the path in between.
        _segment++;
        _accept(candidate.copyWithSegment(_segment), now);
      } else {
        _emit();
      }
      return;
    }
    _distance += d;
    _accept(candidate, now);
  }

  void _accept(TrackPoint p, DateTime now) {
    _spikeStreak = 0;
    _points.add(p);
    _unsaved.add(p);
    _lastMoveAt = now;
    _revision++;
    if (_unsaved.length >= config.flushEveryPoints) _flush();
    final cue = _cues?.onProgress(_distance, activeSeconds, pacer: pacerStatus);
    if (cue != null) _speak(cue);
    _updateInterval();
    _emit();
  }

  void _updateInterval() {
    final engine = _intervalEngine;
    if (engine == null) return;
    final res = engine.update(_distance, activeSeconds);
    _intervalProgress = res.progress;
    if (res.cue != null) _speak(res.cue!);
  }

  /// Periodic housekeeping: display refresh, GPS loss, auto-pause, checkpoint.
  @visibleForTesting
  void tick() {
    if (_phase != TrackerPhase.recording) return;
    final now = _clock();
    if (_lastFixAt != null && now.difference(_lastFixAt!) > config.lostAfter) {
      _gps = GpsStatus.lost;
    }
    if (_autoPauseEnabled && !_autoPaused && _points.isNotEmpty) {
      final recentFix = _lastFixAt != null && now.difference(_lastFixAt!) <= const Duration(seconds: 5);
      final slow = (_lastFix?.speed ?? 0) < _sport.autoPauseSpeed;
      if (recentFix && slow && now.difference(_lastMoveAt) >= config.autoPauseAfter) {
        _autoPause();
      }
    }
    if (!_autoPaused) _updateInterval();
    if (now.difference(_lastFlushAt) >= config.flushEvery) _flush();
    _emit();
  }

  void _autoPause() {
    // Stop at the last movement so the detection delay is not active time.
    _stopClock(at: _lastMoveAt);
    _autoPaused = true;
    _flush();
    _speak('Jeda otomatis.');
  }

  void _autoResume(DateTime now) {
    _autoPaused = false;
    _runningSince = now;
    _lastMoveAt = now;
  }

  // ---- Internals ----------------------------------------------------------

  /// Stops the active clock. Auto-pause stops it at the last movement so the
  /// detection delay is not counted as active time.
  void _stopClock({DateTime? at}) {
    if (_runningSince == null) return;
    final end = at ?? _clock();
    final delta = end.difference(_runningSince!);
    if (!delta.isNegative) _accumulated += delta;
    _runningSince = null;
  }

  void _flush() {
    final id = _sessionId;
    if (id == null) return;
    final batch = List<TrackPoint>.of(_unsaved);
    _unsaved.clear();
    _lastFlushAt = _clock();
    final seconds = activeSeconds;
    final distance = _distance;
    final segment = _segment;
    _writes = _writes.then((_) async {
      try {
        await _repository.checkpoint(
          id,
          newPoints: batch,
          activeSeconds: seconds,
          distanceMeters: distance,
          segment: segment,
        );
      } catch (e) {
        // Keep the points for the next attempt.
        _unsaved.insertAll(0, batch);
        debugPrint('MY TRACK checkpoint failed: $e');
      }
    });
  }

  Future<LocationAccess> _safeAccess({required bool prompt}) async {
    try {
      return await (prompt ? _location.requestAccess() : _location.checkAccess());
    } catch (_) {
      return LocationAccess.denied;
    }
  }

  GpsStatus _statusFor(LocationAccess access) => switch (access) {
    LocationAccess.granted => GpsStatus.ready,
    LocationAccess.serviceDisabled => GpsStatus.serviceDisabled,
    LocationAccess.denied => GpsStatus.denied,
    LocationAccess.deniedForever => GpsStatus.deniedForever,
  };

  void _startTicker() {
    if (!_enableTicker) return;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _stopListening() async {
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();
  }

  void _resetSession() {
    _stopTicker();
    _subscription?.cancel();
    _subscription = null;
    _points.clear();
    _unsaved.clear();
    _distance = 0;
    _segment = 0;
    _sessionId = null;
    _startedAt = null;
    _accumulated = Duration.zero;
    _runningSince = null;
    _lastFixAt = null;
    _autoPaused = false;
    _spikeStreak = 0;
    _cues = null;
    _intervalEngine = null;
    _intervalProgress = null;
    _laps.clear();
    _revision++;
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTicker();
    _subscription?.cancel();
    super.dispose();
  }
}

extension on TrackPoint {
  TrackPoint copyWithSegment(int segment) => TrackPoint(
    timestamp: timestamp,
    elapsedSeconds: elapsedSeconds,
    latitude: latitude,
    longitude: longitude,
    accuracy: accuracy,
    altitude: altitude,
    speed: speed,
    segment: segment,
  );
}
