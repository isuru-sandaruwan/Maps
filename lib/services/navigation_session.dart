import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';

import '../models/place.dart';
import '../models/trip_route.dart';
import 'route_service.dart';
import 'route_tracker.dart';

/// Says instructions aloud.
abstract interface class Speaker {
  Future<void> speak(String text);
  Future<void> stop();
}

/// The phone's own voice.
class PhoneSpeaker implements Speaker {
  final _tts = FlutterTts();
  Future<void>? _ready;

  Future<void> _prepare() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(0.5);
    if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
      await _tts.setAudioAttributesForNavigation();
    }
  }

  @override
  Future<void> speak(String text) async {
    try {
      await (_ready ??= _prepare());
      await _tts.speak(text, focus: true); // Turns music down meanwhile.
    } on Object catch (e) {
      debugPrint('No voice: $e'); // The screen still shows everything.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } on Object catch (e) {
      debugPrint('No voice: $e');
    }
  }
}

/// Positions from the phone about once a second, also with the screen off.
Stream<Fix> phoneFixes() {
  final LocationSettings settings;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      intervalDuration: const Duration(seconds: 1),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Navigation is on',
        notificationText: 'Maps is following your route.',
        notificationChannelName: 'Navigation',
        enableWakeLock: true,
        setOngoing: true,
      ),
    );
  } else {
    settings = const LocationSettings(accuracy: LocationAccuracy.best);
  }
  return Geolocator.getPositionStream(locationSettings: settings).map(
    (p) => Fix(
      (latitude: p.latitude, longitude: p.longitude),
      accuracy: p.accuracy,
      speed: p.speed.isFinite && p.speed > 0 ? p.speed : 0,
      // The direction means nothing when hardly moving.
      heading: p.speed > 1 && p.heading.isFinite ? p.heading : null,
    ),
  );
}

/// A trip in progress: follows the phone, speaks, and finds a new route when
/// the person leaves the old one.
class NavigationSession extends ChangeNotifier {
  NavigationSession({
    required TripRoute route,
    required this.destination,
    required this.mode,
    required this.service,
    required this.speaker,
    required Stream<Fix> fixes,
    this.avoidTolls = false,
    this.avoidHighways = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _follow(route);
    _say(_tracker.opening);
    _subscription = fixes.listen(_onFix, onError: (_) => _setLost(true));
  }

  final Place destination;
  final TravelMode mode;
  final RouteService service;
  final Speaker speaker;
  final bool avoidTolls;
  final bool avoidHighways;
  final DateTime Function() _clock;

  late final StreamSubscription<Fix> _subscription;
  late RouteTracker _tracker;
  List<SpeedZone> _zones = const [];
  DateTime? _nextReroute;
  int _failures = 0;
  bool _closed = false;

  TripRoute get route => _tracker.route;
  Progress? progress;

  /// Metres per second.
  double speed = 0;
  bool muted = false;
  bool rerouting = false;

  /// True when the phone can't tell where it is.
  bool lost = false;

  /// Why the last new route could not be found.
  String? rerouteError;

  bool get arrived => progress?.arrived ?? false;
  DateTime get arrival =>
      _clock().add(Duration(seconds: (progress?.secondsLeft ?? 0).round()));

  /// The speed limit here in km/h, or null when the map doesn't have it.
  int? get speedLimit {
    final now = progress;
    if (now == null || now.offRoute || !mode.isMotor) return null;
    final segment = now.segment;
    for (final zone in _zones) {
      if (segment >= zone.from && segment < zone.to) return zone.kmh;
    }
    return null;
  }

  RouteStep get nextStep => route.steps[progress?.step ?? 1];

  void toggleMuted() {
    muted = !muted;
    if (muted) unawaited(speaker.stop());
    notifyListeners();
  }

  void _follow(TripRoute route) {
    final tracker = _tracker = RouteTracker(route, mode);
    _zones = const [];
    if (mode.isMotor) {
      unawaited(
        service.speedLimits(route, mode).then((zones) {
          if (_closed || !identical(tracker, _tracker)) return;
          _zones = zones;
          notifyListeners();
        }),
      );
    }
  }

  void _say(String? text) {
    if (text != null && !muted && !_closed) unawaited(speaker.speak(text));
  }

  void _setLost(bool value) {
    if (_closed || lost == value) return;
    lost = value;
    notifyListeners();
  }

  void _onFix(Fix fix) {
    if (_closed || arrived) return;
    if (fix.accuracy > 100) return _setLost(true); // Too vague to follow.
    lost = false;
    speed = fix.speed;
    final now = progress = _tracker.update(fix);
    _say(_tracker.announcement(now, fix.speed));
    if (now.arrived) {
      unawaited(_subscription.cancel());
    } else if (now.offRoute && !rerouting) {
      unawaited(_reroute(fix));
    }
    notifyListeners();
  }

  Future<void> _reroute(Fix fix) async {
    if (_nextReroute case final next? when _clock().isBefore(next)) return;
    rerouting = true;
    if (_failures == 0) _say('Finding a new route.');
    try {
      final found = await service.routes(
        fix.point,
        (latitude: destination.latitude, longitude: destination.longitude),
        mode: mode,
        avoidTolls: avoidTolls,
        avoidHighways: avoidHighways,
        alternatives: 0,
        heading: fix.heading,
      );
      if (_closed) return;
      _failures = 0;
      rerouteError = null;
      _follow(found.first);
      progress = _tracker.update(fix);
      _say(_tracker.opening);
    } on RouteException catch (e) {
      _failures++;
      rerouteError = e.message;
    }
    // Waits 10, 20, 40, then 60 seconds, to go easy on a free server.
    _nextReroute = _clock().add(
      Duration(seconds: (10 << _failures.clamp(0, 3)).clamp(10, 60)),
    );
    rerouting = false;
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_subscription.cancel());
    unawaited(speaker.stop());
    super.dispose();
  }
}
