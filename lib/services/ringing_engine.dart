import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notification_service.dart';

Future<void> _cancelOrderNotification(int orderItemId) =>
    NotificationService().cancelOrderNotification(orderItemId);

Future<void> _cancelNotifications() =>
    NotificationService().cancelAllNotifications();

/// Owns the single audio player and all per-order alert deadlines.
class RingingEngine {
  static final RingingEngine _instance = RingingEngine._internal();
  factory RingingEngine() => _instance;

  static const _statePreferenceKey = 'dokaan_order_alert_state_v2';
  final AudioPlayer _audioPlayer;
  final Future<void> Function(int) _cancelNotification;
  final Future<void> Function() _cancelAllNotifications;
  final Future<void> Function()? _testStartPlayback;
  final Future<void> Function()? _testStopPlayback;
  final Map<String, DateTime> _deadlines = {};
  final Map<String, Timer> _deadlineTimers = {};
  final Set<String> _terminalKeys = {};
  final Set<String> _silencedKeys = {};
  final List<VoidCallback> _listeners = [];

  late final Future<void> _audioSetup;
  Future<void>? _stateLoad;
  Future<void> _persistenceQueue = Future<void>.value();
  Timer? _countdownTimer;
  String? _currentBannerKey;
  int _remainingSeconds = 0;
  bool _isPlaying = false;
  Future<void>? _audioStart;
  int _audioGeneration = 0;

  RingingEngine._internal()
    : _audioPlayer = AudioPlayer(),
      _cancelNotification = _cancelOrderNotification,
      _cancelAllNotifications = _cancelNotifications,
      _testStartPlayback = null,
      _testStopPlayback = null {
    _audioSetup = _configureAudioPlayer();
  }

  @visibleForTesting
  RingingEngine.test({
    AudioPlayer? audioPlayer,
    Future<void> Function(int)? cancelNotification,
    Future<void> Function()? cancelAllNotifications,
    Future<void> Function()? startPlayback,
    Future<void> Function()? stopPlayback,
  }) : _audioPlayer = audioPlayer ?? AudioPlayer(),
       _cancelNotification = cancelNotification ?? _cancelOrderNotification,
       _cancelAllNotifications = cancelAllNotifications ?? _cancelNotifications,
       _testStartPlayback = startPlayback,
       _testStopPlayback = stopPlayback {
    _audioSetup = audioPlayer == null
        ? Future<void>.value()
        : _configureAudioPlayer();
  }

  bool get isPlaying => _isPlaying;
  int get remainingSeconds => _remainingSeconds;
  String? get currentBannerKey => _currentBannerKey;
  Set<String> get activeRingingKeys => Set.unmodifiable(_deadlines.keys);

  Future<void> _configureAudioPlayer() async {
    try {
      await _audioPlayer.setReleaseMode(ReleaseMode.loop);
      await _audioPlayer.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.alarm,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
        ),
      );
    } catch (error) {
      debugPrint('Unable to configure order alert audio: $error');
    }
  }

  Future<void> _ensureStateLoaded() {
    return _stateLoad ??= _loadState();
  }

  Future<void> _loadState() async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(_statePreferenceKey);
    if (encoded == null) return;

    final state = jsonDecode(encoded) as Map<String, dynamic>;
    final terminal = state['terminal'];
    if (terminal is List) {
      _terminalKeys.addAll(terminal.whereType<String>());
    }

    final silenced = state['silenced'];
    if (silenced is List) {
      _silencedKeys.addAll(silenced.whereType<String>());
    }

    final deadlines = state['deadlines'];
    final expiredKeys = <String>[];
    if (deadlines is Map<String, dynamic>) {
      final now = DateTime.now();
      for (final entry in deadlines.entries) {
        final timestamp = entry.value;
        if (timestamp is! int || _terminalKeys.contains(entry.key)) continue;
        final deadline = DateTime.fromMillisecondsSinceEpoch(timestamp);
        if (!deadline.isAfter(now)) {
          _terminalKeys.add(entry.key);
          _silencedKeys.remove(entry.key);
          expiredKeys.add(entry.key);
          continue;
        }
        _deadlines[entry.key] = deadline;
        _scheduleDeadline(entry.key, deadline);
      }
    }

    _updateCountdown();
    for (final key in expiredKeys) {
      await _cancelLocalNotification(_itemIdFor(key));
    }
    if (_terminalKeys.isNotEmpty || _deadlines.isNotEmpty) {
      await _persistState();
    }
  }

  Future<void> _persistState() async {
    final snapshot = jsonEncode({
      'deadlines': {
        for (final entry in _deadlines.entries)
          entry.key: entry.value.millisecondsSinceEpoch,
      },
      'terminal': _terminalKeys.toList(),
      'silenced': _silencedKeys.toList(),
    });

    _persistenceQueue = _persistenceQueue.then((_) async {
      try {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(_statePreferenceKey, snapshot);
      } catch (error) {
        debugPrint('Unable to persist order alert state: $error');
      }
    });
    await _persistenceQueue;
  }

  void addListener(VoidCallback listener) {
    if (!_listeners.contains(listener)) _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void _notifyListeners() {
    for (final listener in List<VoidCallback>.from(_listeners)) {
      listener();
    }
  }

  /// Registers only unseen order items. Existing deadlines are never extended.
  Future<Set<String>> triggerAlertForItems(
    List<String> alertKeys, {
    int durationSeconds = 60,
  }) async {
    await _ensureStateLoaded();
    await _reconcilePlayback();

    final newlyRegistered = <String>{};
    final deadline = DateTime.now().add(Duration(seconds: durationSeconds));
    for (final key in alertKeys) {
      if (_terminalKeys.contains(key) || _deadlines.containsKey(key)) continue;
      _deadlines[key] = deadline;
      _scheduleDeadline(key, deadline);
      newlyRegistered.add(key);
    }

    if (newlyRegistered.isNotEmpty) await _persistState();
    await _reconcilePlayback();
    _notifyListeners();
    return newlyRegistered;
  }

  void _scheduleDeadline(String key, DateTime deadline) {
    _deadlineTimers.remove(key)?.cancel();
    final delay = deadline.difference(DateTime.now());
    if (delay <= Duration.zero) {
      unawaited(_expireAlert(key));
      return;
    }
    _deadlineTimers[key] = Timer(delay, () => unawaited(_expireAlert(key)));
  }

  Future<void> _expireAlert(String key) async {
    final deadline = _deadlines[key];
    if (deadline == null || deadline.isAfter(DateTime.now())) {
      if (deadline != null) _scheduleDeadline(key, deadline);
      return;
    }

    _deadlineTimers.remove(key)?.cancel();
    _deadlines.remove(key);
    _silencedKeys.remove(key);
    _terminalKeys.add(key);
    _updateCountdown();
    await _reconcilePlayback();
    await _persistState();
    await _cancelLocalNotification(_itemIdFor(key));
    _notifyListeners();
  }

  List<String> _expireDueAlerts() {
    final now = DateTime.now();
    final expired = _deadlines.entries
        .where((entry) => !entry.value.isAfter(now))
        .map((entry) => entry.key)
        .toList();
    for (final key in expired) {
      _deadlineTimers.remove(key)?.cancel();
      _deadlines.remove(key);
      _silencedKeys.remove(key);
      _terminalKeys.add(key);
    }
    _updateCountdown();
    return expired;
  }

  Future<void> silenceItem(String alertKey, {int? orderItemId}) async {
    await _ensureStateLoaded();
    if (_deadlines.containsKey(alertKey)) {
      _silencedKeys.add(alertKey);
    }
    await _reconcilePlayback();
    await _persistState();
    await _cancelLocalNotification(orderItemId ?? _itemIdFor(alertKey));
    _notifyListeners();
  }

  /// Un-silences after a failed status request, preserving the original deadline.
  Future<void> restoreItem(String alertKey) async {
    await _ensureStateLoaded();
    await _reconcilePlayback();
    if (_deadlines.containsKey(alertKey) &&
        !_terminalKeys.contains(alertKey) &&
        _silencedKeys.remove(alertKey)) {
      await _persistState();
      await _reconcilePlayback();
      _notifyListeners();
    }
  }

  /// Marks a confirmed accepted/rejected order terminal so stale polling cannot revive it.
  Future<void> resolveItem(String alertKey, {int? orderItemId}) async {
    await _ensureStateLoaded();
    _deadlineTimers.remove(alertKey)?.cancel();
    _deadlines.remove(alertKey);
    _silencedKeys.remove(alertKey);
    _terminalKeys.add(alertKey);
    _updateCountdown();
    await _reconcilePlayback();
    await _persistState();
    await _cancelLocalNotification(orderItemId ?? _itemIdFor(alertKey));
    _notifyListeners();
  }

  /// Synchronizes orders changed outside this app, after a successful API fetch.
  Future<void> syncResolvedKeys(List<String> currentPendingKeys) async {
    await _ensureStateLoaded();
    final pending = currentPendingKeys.toSet();
    final resolved = _deadlines.keys
        .where((key) => !pending.contains(key))
        .toList();

    for (final key in resolved) {
      _deadlineTimers.remove(key)?.cancel();
      _deadlines.remove(key);
      _silencedKeys.remove(key);
      _terminalKeys.add(key);
    }

    _updateCountdown();
    await _reconcilePlayback();
    if (resolved.isNotEmpty) await _persistState();
    for (final key in resolved) {
      await _cancelLocalNotification(_itemIdFor(key));
    }
    _notifyListeners();
  }

  /// Stops all current alerts without discarding deadlines; polling cannot restart them.
  Future<void> silenceAll({String reason = 'manual_or_logout'}) async {
    await _ensureStateLoaded();
    debugPrint('Silencing active order alerts: $reason');
    _silencedKeys.addAll(_deadlines.keys);
    await _stopAudio();
    await _persistState();
    try {
      await _cancelAllNotifications();
    } catch (error) {
      debugPrint('Unable to cancel active order notifications: $error');
    }
    _notifyListeners();
  }

  Future<void> silenceItemById(int orderItemId) async {
    await _ensureStateLoaded();
    String? matchingKey;
    for (final key in _deadlines.keys) {
      if (_itemIdFor(key) == orderItemId) {
        matchingKey = key;
        break;
      }
    }
    if (matchingKey != null) {
      await silenceItem(matchingKey, orderItemId: orderItemId);
    }
  }

  Future<void> _reconcilePlayback() async {
    final expired = _expireDueAlerts();
    final hasAudibleAlert = _deadlines.keys.any(
      (key) => !_silencedKeys.contains(key),
    );
    if (hasAudibleAlert) {
      _currentBannerKey ??= _deadlines.keys.firstWhere(
        (key) => !_silencedKeys.contains(key),
      );
      _updateCountdown();
      if (!_isPlaying) await _startAudio();
    } else {
      _currentBannerKey = _deadlines.isEmpty ? null : _deadlines.keys.first;
      _updateCountdown();
      await _stopAudio();
    }
    if (expired.isNotEmpty) {
      await _persistState();
      for (final key in expired) {
        await _cancelLocalNotification(_itemIdFor(key));
      }
    }
  }

  Future<void> _startAudio() async {
    if (_audioStart != null) {
      await _audioStart;
      return;
    }
    final start = _playAudio();
    _audioStart = start;
    try {
      await start;
    } finally {
      if (identical(_audioStart, start)) _audioStart = null;
    }
  }

  Future<void> _playAudio() async {
    final generation = ++_audioGeneration;
    try {
      if (_testStartPlayback != null) {
        await _testStartPlayback();
      } else {
        await _audioSetup;
        await _audioPlayer.setVolume(1.0);
        await _audioPlayer.play(AssetSource('audio/new_order_audio.aac'));
      }
      if (generation != _audioGeneration ||
          !_deadlines.keys.any((key) => !_silencedKeys.contains(key))) {
        await _audioPlayer.stop();
        return;
      }
      _isPlaying = true;
    } catch (error) {
      _isPlaying = false;
      debugPrint('Unable to start order alert audio: $error');
    }
  }

  Future<void> _stopAudio() async {
    ++_audioGeneration;
    _isPlaying = false;
    try {
      if (_testStopPlayback != null) {
        await _testStopPlayback();
      } else {
        await _audioPlayer.stop();
      }
    } catch (error) {
      debugPrint('Unable to stop order alert audio: $error');
    }
  }

  void _updateCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_deadlines.isEmpty) {
      _remainingSeconds = 0;
      _currentBannerKey = null;
      return;
    }

    void update() {
      if (_deadlines.isEmpty) {
        _remainingSeconds = 0;
        _currentBannerKey = null;
        return;
      }
      final earliest = _deadlines.values.reduce(
        (a, b) => a.isBefore(b) ? a : b,
      );
      final remaining = earliest.difference(DateTime.now()).inMilliseconds;
      _remainingSeconds = remaining <= 0 ? 0 : (remaining / 1000).ceil();
      if (_currentBannerKey == null ||
          !_deadlines.containsKey(_currentBannerKey)) {
        _currentBannerKey = _deadlines.keys.first;
      }
    }

    update();
    if (_deadlines.length > 1 || _remainingSeconds > 0) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        update();
        _notifyListeners();
      });
    }
  }

  int _itemIdFor(String key) {
    final match = RegExp(r'_item(\d+)$').firstMatch(key);
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  Future<void> _cancelLocalNotification(int orderItemId) async {
    try {
      await _cancelNotification(orderItemId);
    } catch (error) {
      debugPrint('Unable to cancel order notification $orderItemId: $error');
    }
  }

  void dispose() {
    _countdownTimer?.cancel();
    for (final timer in _deadlineTimers.values) {
      timer.cancel();
    }
    _deadlineTimers.clear();
    unawaited(_stopAudio());
    if (_testStartPlayback == null) _audioPlayer.dispose();
  }
}
