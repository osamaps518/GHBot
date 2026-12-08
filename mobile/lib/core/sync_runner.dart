import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart';

import '../auth/auth_session.dart';
import '../food_log/food_log_api.dart';
import '../foods/foods_api.dart';
import 'api_failure.dart';
import 'database.dart';

/// Sends one user's unsent own foods and diary entries from their database
/// to the server, each with its own call, then brings down what changed
/// there (decision 31).
class SyncRunner {
  /// Callers pass `session:` and `database:`; private named parameters keep
  /// the fields private.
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

  /// The run in progress, if any.
  Future<void>? _running;

  /// Set when a run is asked for during one: one more run follows it.
  var _again = false;

  /// After a failed run, the next one starts on this timer. The wait starts
  /// at 30 s and doubles up to 5 min, and starts over after a run that
  /// succeeds.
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

  /// Runs now, then whenever the app returns to the foreground, and 2 s
  /// after the last local change to the diary, its own writes included, or
  /// after an own food is saved on the phone, until [close]. Storing foods
  /// the server sent doesn't count (decision 31). There is no background job:
  /// the app runs it only while open.
  void start() {
    _localChanges = _database
        .tableUpdates(TableUpdateQuery.onTable(_database.foodLogEntryTable))
        .listen((_) => _runSoon());
    _ownFoodSaves = _database.ownFoodSaved.listen((_) => _runSoon());
    _lifecycle = AppLifecycleListener(onResume: run);
    run();
  }

  /// Runs 2 s after the last call, so a burst of changes makes one run.
  void _runSoon() {
    _afterChange?.cancel();
    _afterChange = Timer(const Duration(seconds: 2), run);
  }

  /// Sends the unsent own foods, entries and own food deletes, then pulls,
  /// one run at a time.
  /// Asked for during a run, it makes one more run after that one, however
  /// often it was asked. The future completes when no run is left.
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

  /// Sends, each in turn: the unsent own foods, which are new foods and
  /// changes, each read again just before it goes, so a food deleted while
  /// an earlier call was in flight sends no change; then the unsent entries;
  /// then the deletes of own foods; then pulls (decision 31). Foods go
  /// first, so a new own food's entries go in the same run; the entries of
  /// an own food still unsent or refused wait ([AppDatabase.entriesToSend]).
  /// Deletes go after the entries, so the server still has the food when
  /// they arrive. A failed call stops the run, and the retry timer starts:
  /// after a failed send, the pull waits for the next run. An entry that
  /// waited for its food and can go after the deletes and the pull, such as
  /// one behind a food change the server has since deleted, makes one more
  /// run follow at once, since no write on the phone will. Another user's sign-in stops the run too:
  /// this user's rows are never sent or pulled with it.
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
