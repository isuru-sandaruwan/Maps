import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';

import '../models/place.dart';
import '../models/trip_route.dart';
import 'route_service.dart';
import 'route_tracker.dart';
import 'vehicle_motion.dart';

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

/// Positions from the phone as often as it has them, about once a second, also
/// with the screen off.
///
/// The phone's location plugin keeps one stream for the whole app and ignores
/// the settings of a second one. So cancel any other stream before this one.
Stream<Fix> phoneFixes() {
  final LocationSettings settings;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    settings = AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      intervalDuration: const Duration(milliseconds: 500),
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
      time: p.timestamp,
    ),
  );
}

/// A faster way that came up during the trip, for the person to choose.
class RouteOffer {
  RouteOffer(this.route, this.saves, TravelMode mode)
    : tracker = RouteTracker(route, mode);

  final TripRoute route;

  /// Seconds.
  final double saves;
  final RouteTracker tracker;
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
    List<Place> stops = const [],
    this.avoidTolls = false,
    this.avoidHighways = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       _stops = [...stops] {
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

  /// How often the traffic is checked. Each check is one or two of the
  /// 100,000 requests a month that Mapbox gives for free.
  static const _refreshEvery = Duration(minutes: 2);

  /// A shorter gain, in seconds, is not worth asking about.
  static const _worthwhile = 60.0;

  /// A route asked for in advance is no use after this.
  static const _freshFor = Duration(seconds: 12);

  late final StreamSubscription<Fix> _subscription;
  late RouteTracker _tracker;
  final List<Place> _stops;

  /// How many of the stops on the present route are behind.
  int _legsDone = 0;
  Fix? _lastFix;
  DateTime? _nextReroute;
  late DateTime _nextRefresh = _clock().add(_refreshEvery);
  int _failures = 0;
  int _request = 0;
  bool _closed = false;
  ({DateTime at, GeoPoint from, Future<List<TripRoute>?> answer})? _early;
  RouteOffer? _refused;

  /// Where to draw the vehicle between two positions.
  final motion = VehicleMotion();

  TripRoute get route => _tracker.route;
  Progress? progress;

  /// Stops still ahead, before [destination].
  List<Place> get stops => List.unmodifiable(_stops);

  /// A faster way to choose, or null.
  RouteOffer? offer;

  /// Metres travelled on earlier routes of this trip. A new route starts where
  /// the phone is, so its own progress starts at zero again.
  double travelledBefore = 0;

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

  /// Seconds to the next stop, or null when there is none.
  double? get secondsToStop => _stops.isEmpty
      ? null
      : (progress?.secondsLeft ?? route.seconds) -
            _tracker.secondsAfter(_legEnd);

  double get _legEnd =>
      route.legEnds.elementAtOrNull(_legsDone) ?? route.length;

  /// The speed limit here in km/h, or null when the map doesn't have it.
  int? get speedLimit {
    final now = progress;
    if (now == null || now.offRoute || !mode.isMotor) return null;
    return route.limits.elementAtOrNull(now.segment);
  }

  /// The road the person is on, or null where it has no name.
  String? get road {
    final step = (progress?.step ?? 1) - 1;
    return step < 0 ? null : route.steps[step].streets.lastOrNull;
  }

  RouteStep get nextStep => route.steps[progress?.step ?? 1];

  /// The place that [nextStep] arrives at.
  Place get nextPlace => _stops.firstOrNull ?? destination;

  void toggleMuted() {
    muted = !muted;
    if (muted) unawaited(speaker.stop());
    notifyListeners();
  }

  // Stops and offers --------------------------------------------------------

  /// Goes to [place] first, and then on as planned.
  Future<bool> addStop(Place place) => _change(() => _stops.insert(0, place));

  Future<bool> removeStop(Place place) => _change(() => _stops.remove(place));

  /// Plans again after [change]. Without an answer everything stays the same.
  Future<bool> _change(void Function() change) async {
    final before = [..._stops];
    change();
    rerouting = true;
    offer = null;
    notifyListeners();
    final request = ++_request;
    try {
      final found = await _ask(_lastFix, alternatives: false);
      if (_closed || request != _request) return false;
      _adopt(found.first);
      _say(_tracker.opening);
      return true;
    } on RouteException catch (e) {
      if (_closed || request != _request) return false;
      _stops
        ..clear()
        ..addAll(before);
      rerouteError = e.message;
      return false;
    } finally {
      if (request == _request) rerouting = false;
      if (!_closed) notifyListeners();
    }
  }

  void takeOffer() {
    final taken = offer;
    if (taken == null) return;
    _request++; // Answers about the old route no longer matter.
    rerouting = false;
    _adopt(taken.route);
    notifyListeners();
  }

  void refuseOffer() {
    _refused = offer;
    offer = null;
    notifyListeners();
  }

  // Following ---------------------------------------------------------------

  void _follow(TripRoute route) {
    travelledBefore += progress?.travelled ?? 0;
    _tracker = RouteTracker(route, mode);
    _legsDone = 0;
    _setLimit();
    _nextRefresh = _clock().add(_refreshEvery);
  }

  /// Follows [route] from where the phone is now.
  void _adopt(TripRoute route) {
    _follow(route);
    offer = null;
    _early = null;
    _failures = 0;
    rerouteError = null;
    if (_lastFix case final fix?) _join(fix);
  }

  /// Finds the place on a route that was just taken. The part of it that is
  /// already behind was counted on the route before.
  void _join(Fix fix) {
    _place(fix);
    travelledBefore = math.max(0, travelledBefore - progress!.travelled);
  }

  void _place(Fix fix) {
    final now = progress = _tracker.update(fix);
    motion.update(route, now, fix, _clock());
  }

  /// Positions may match the route up to the next stop, and a little further
  /// so that driving past it is noticed.
  void _setLimit() =>
      _tracker.limit = _stops.isEmpty ? double.infinity : _legEnd + 60;

  void _passStops(Fix fix, Progress now) {
    while (_stops.isNotEmpty) {
      final stop = _stops.first;
      final distance = metresBetween(fix.point, (
        latitude: stop.latitude,
        longitude: stop.longitude,
      ));
      final left = _legEnd - now.travelled;
      // Often one parks beside the road, away from the end of the line.
      final there =
          left < 20 ||
          left < 300 && distance < 40 ||
          now.offRoute && distance < 120;
      if (!there) return;
      _stops.removeAt(0);
      _legsDone++;
      _setLimit();
      _early = null;
      offer = null;
      _request++; // An answer on the way would still lead to this stop.
      rerouting = false;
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
    _lastFix = fix;
    _place(fix);
    _checkOffer(fix);
    final now = progress!;
    _say(_tracker.announcement(now, fix.speed));
    _passStops(fix, now);
    if (now.arrived) {
      offer = null;
      unawaited(_subscription.cancel());
    } else if (now.offRoute) {
      if (!rerouting) unawaited(_reroute());
    } else if (now.doubtful) {
      _askEarly(fix);
    } else if (mode.isMotor &&
        !rerouting &&
        now.metresLeft > 1000 &&
        !_clock().isBefore(_nextRefresh)) {
      unawaited(_refresh(fix));
    }
    notifyListeners();
  }

  /// Turning onto the offered way takes the offer. Driving past the place
  /// where it begins ends it.
  void _checkOffer(Fix fix) {
    final offered = offer;
    if (offered == null) return;
    final now = progress!, there = offered.tracker.update(fix);
    if ((now.offRoute || now.doubtful) && !there.away && !there.doubtful) {
      takeOffer();
    } else if (there.offRoute && !now.doubtful) {
      offer = null;
    }
  }

  // Asking for routes -------------------------------------------------------

  static GeoPoint _at(Place place) =>
      (latitude: place.latitude, longitude: place.longitude);

  Future<List<TripRoute>> _ask(
    Fix? from, {
    required bool alternatives,
    bool moving = true,
  }) => service.routes(
    [from?.point ?? route.points.first, ..._stops.map(_at), _at(destination)],
    mode: mode,
    avoidTolls: avoidTolls,
    avoidHighways: avoidHighways,
    alternatives: alternatives,
    heading: from?.heading,
    // By the time the answer is here, the next few seconds are driven.
    clearAhead: moving && from != null && from.speed > 3
        ? from.speed * 4
        : null,
  );

  /// Asks for a way on at the first sign of a missed turn. If it was one, the
  /// answer is there by the time that is certain.
  void _askEarly(Fix fix) {
    final last = _early?.at;
    if (rerouting ||
        last != null && _clock().difference(last) < _freshFor ||
        _waiting) {
      return;
    }
    _early = (
      at: _clock(),
      from: fix.point,
      answer: _ask(fix, alternatives: false)
          .then<List<TripRoute>?>((found) => found)
          .catchError((Object _) => null, test: (e) => e is RouteException),
    );
  }

  bool get _waiting => _nextReroute != null && _clock().isBefore(_nextReroute!);

  Future<void> _reroute() async {
    if (_waiting) return;
    rerouting = true;
    offer = null;
    final request = ++_request;
    // Said only when it takes long. A quick answer speaks for itself.
    final slow = Timer(const Duration(seconds: 3), () {
      if (_failures == 0) _say('Finding a new route.');
    });
    try {
      final early = _early;
      _early = null;
      List<TripRoute>? found;
      if (early != null && _clock().difference(early.at) < _freshFor) {
        found = await early.answer;
        if (_closed || request != _request) return;
        // The vehicle may have gone yet another way meanwhile.
        if (found != null && metresBetween(early.from, _lastFix!.point) > 15) {
          final there = RouteTracker(found.first, mode).update(_lastFix!);
          if (there.away || there.doubtful) found = null;
        }
      }
      found ??= await _ask(_lastFix, alternatives: false);
      if (_closed || request != _request) return;
      _adopt(found.first);
      _say(_tracker.opening);
    } on RouteException catch (e) {
      if (_closed || request != _request) return;
      _failures++;
      rerouteError = e.message;
    } finally {
      slow.cancel();
      if (request == _request) {
        // Waits 3 seconds after an answer, and longer after each failure.
        _nextReroute = _clock().add(
          Duration(
            seconds: _failures == 0
                ? 3
                : (5 << (_failures - 1).clamp(0, 4)).clamp(5, 60),
          ),
        );
        rerouting = false;
      }
      if (!_closed) notifyListeners();
    }
  }

  /// Brings the traffic on this route up to date, and offers a faster one if
  /// there is one.
  Future<void> _refresh(Fix fix) async {
    _nextRefresh = _clock().add(_refreshEvery);
    final asked = _tracker, request = ++_request;
    bool outdated() =>
        _closed ||
        arrived ||
        rerouting ||
        request != _request ||
        !identical(asked, _tracker) ||
        progress!.offRoute;
    try {
      final found = await _ask(fix, alternatives: true, moving: false);
      if (outdated()) return;
      var same = found.where(asked.isFollowedBy).firstOrNull;
      if (same == null) {
        same = await _askPresent(asked);
        if (outdated()) return;
      }
      final best = found.reduce((a, b) => a.seconds <= b.seconds ? a : b);
      final left = same?.seconds ?? progress!.secondsLeft;
      final now = progress!;
      if (same != null) {
        _follow(same);
        _tracker.resume(asked, now);
        _join(_lastFix!);
      }
      _consider(best, left - best.seconds, left);
      notifyListeners();
    } on RouteException {
      // The route goes on with the traffic known before.
    }
  }

  /// The present route with the traffic of now, by asking for a way that
  /// leads through a few places on it.
  Future<TripRoute?> _askPresent(RouteTracker asked) async {
    final from = progress!.travelled;
    final points = [progress!.point];
    final passing = <int>{};
    var start = from;
    for (var leg = _legsDone; leg < route.legEnds.length; leg++) {
      final end = route.legEnds[leg];
      if (end - start > 1500 && points.length < 18) {
        for (final share in [0.25, 0.5, 0.75]) {
          passing.add(points.length);
          points.add(route.pointAt(start + (end - start) * share));
        }
      }
      points.add(route.pointAt(end));
      start = end;
    }
    try {
      final found = await service.routes(
        points,
        mode: mode,
        avoidTolls: avoidTolls,
        avoidHighways: avoidHighways,
        alternatives: false,
        heading: _lastFix?.heading,
        passing: passing,
      );
      return found.where(asked.isFollowedBy).firstOrNull;
    } on RouteException {
      return null;
    }
  }

  void _consider(TripRoute best, double saves, double left) {
    final before = offer;
    offer = null;
    if (_tracker.isFollowedBy(best)) return;
    if (saves < _worthwhile || saves < left * 0.03) return;
    final refused = _refused;
    if (refused != null &&
        refused.tracker.isFollowedBy(best) &&
        saves < refused.saves + 120) {
      return;
    }
    offer = RouteOffer(best, saves, mode);
    if (before == null || !before.tracker.isFollowedBy(best)) {
      final minutes = (saves / 60).round();
      _say(
        'A faster route is available. '
        'It saves $minutes ${minutes == 1 ? 'minute' : 'minutes'}.',
      );
    }
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_subscription.cancel());
    unawaited(speaker.stop());
    super.dispose();
  }
}
