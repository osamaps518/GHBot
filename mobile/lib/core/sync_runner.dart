import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart';

import '../auth/auth_session.dart';
import '../food_log/food_log_api.dart';
import '../foods/foods_api.dart';
import 'api_failure.dart';
import 'database.dart';

/// Synchronizes one user's database until closed or the identity changes.
/// See docs/design/sync.md for ordering and recovery (ADR-0020).
class SyncRunner {
  SyncRunner({
    required this._session,
    required this.userId,
    required this._database,
  }) : _foodsApi = FoodsApi(_session),
       _foodLogApi = FoodLogApi(_session);

  final AuthSession _session;

  /// The user whose database this is.
  final String userId;
  final AppDatabase _database;
  final FoodsApi _foodsApi;
  final FoodLogApi _foodLogApi;

  Future<void>? _running;

  /// Set when a run is asked for during one: one more run follows it.
  var _again = false;

  Timer? _retry;
  var _retryAfter = _firstRetry;
  static const _firstRetry = Duration(seconds: 30);
  static const _lastRetry = Duration(minutes: 5);

  /// Set by [close]: no call or run starts after it.
  var _closed = false;

  StreamSubscription<void>? _localChanges;
  StreamSubscription<void>? _ownFoodSaves;
  Timer? _afterChange;
  AppLifecycleListener? _lifecycle;

  /// Runs immediately, on resume and two seconds after the last diary write
  /// or local own-food save. Call once and pair with [close].
  void start() {
    _localChanges = _database
        .tableUpdates(TableUpdateQuery.onTable(_database.foodLogEntryTable))
        .listen((_) => _runSoon());
    _ownFoodSaves = _database.ownFoodSaved.listen((_) => _runSoon());
    _lifecycle = AppLifecycleListener(onResume: run);
    run();
  }

  void _runSoon() {
    _afterChange?.cancel();
    _afterChange = Timer(const Duration(seconds: 2), run);
  }

  /// Coalesces concurrent requests into one follow-up pass. Completes when
  /// idle, including when an API failure has scheduled a later retry.
  Future<void> run() {
    if (_closed) return Future.value();
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _runUntilDone();
  }

  /// Stops the runner. The future completes when the call in progress, if
  /// any, has finished, so the database can close after it.
  Future<void> close() {
    _closed = true;
    _retry?.cancel();
    _afterChange?.cancel();
    _lifecycle?.dispose();
    unawaited(_localChanges?.cancel());
    unawaited(_ownFoodSaves?.cancel());
    return _running ?? Future.value();
  }

  Future<void> _runUntilDone() async {
    try {
      do {
        _again = false;
        await _runOnce();
      } while (_again && !_closed);
    } finally {
      _running = null;
    }
  }

  Future<void> _runOnce() async {
    _retry?.cancel();
    try {
      for (final queued in await _database.unsentOwnFoods()) {
        final food = await _database.unsentOwnFood(queued.id);
        if (_closed || _session.userId != userId) return;
        if (food != null) await _foodsApi.send(_database, food);
      }
      for (final entry in await _database.entriesToSend()) {
        if (_closed || _session.userId != userId) return;
        await _foodLogApi.send(_database, entry);
      }
      final waiting = await _waitingEntryIds();
      for (final food in await _database.unsentOwnFoodDeletes()) {
        if (_closed || _session.userId != userId) return;
        await _foodsApi.sendDelete(_database, food);
      }
      if (_closed || _session.userId != userId) return;
      await _foodLogApi.pull(_database, userId);
      final released = await _database.entriesToSend();
      if (released.any((entry) => waiting.contains(entry.id))) _again = true;
    } on ApiFailure {
      if (!_closed) _retryLater();
      return;
    }
    _retryAfter = _firstRetry;
  }

  /// The IDs of the unsent entries that wait for their food, which the
  /// deletes or the pull may release.
  Future<Set<String>> _waitingEntryIds() async {
    final sendable = {
      for (final entry in await _database.entriesToSend()) entry.id,
    };
    return {
      for (final entry in await _database.unsentEntries())
        if (!sendable.contains(entry.id)) entry.id,
    };
  }

  void _retryLater() {
    _retry = Timer(_retryAfter, run);
    final doubled = _retryAfter * 2;
    _retryAfter = doubled < _lastRetry ? doubled : _lastRetry;
  }
}
