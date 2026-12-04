import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../domain/models/sport.dart';
import '../../domain/models/workout_plan.dart';

/// Local SQLite storage for custom structured interval workout templates.
class IntervalRepository {
  IntervalRepository(this._db);

  final Database _db;
  static const _table = 'interval_workouts';

  Future<List<IntervalWorkout>> all() async {
    final rows = await _db.query(_table, orderBy: 'created_at DESC, id DESC');
    return [for (final r in rows) _fromRow(r)];
  }

  Future<int> insert(IntervalWorkout w) => _db.insert(_table, {
    'name': w.name.trim(),
    'sport': w.sport.id,
    'steps': jsonEncode([for (final s in w.steps) s.toJson()]),
    'created_at': (w.createdAt ?? DateTime.now()).millisecondsSinceEpoch,
  });

  Future<void> delete(int id) => _db.delete(_table, where: 'id = ?', whereArgs: [id]);

  Future<void> clearAll() => _db.delete(_table);

  static IntervalWorkout _fromRow(Map<String, Object?> r) {
    final rawSteps = jsonDecode(r['steps']! as String) as List<Object?>;
    return IntervalWorkout(
      id: r['id']! as int,
      name: r['name']! as String,
      sport: Sport.fromId(r['sport']! as String),
      steps: [for (final s in rawSteps) IntervalStep.fromJson(Map<String, Object?>.from(s! as Map))],
      builtIn: false,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
    );
  }
}
