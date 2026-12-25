import 'package:material_ui/material_ui.dart';

import '../models/place.dart';
import '../models/trip_route.dart';
import '../services/navigation_session.dart';
import '../services/trip_planner.dart';
import '../trip_view.dart';
import 'theme.dart';
import 'trip_progress_bar.dart';
import 'widgets.dart';

/// Everything shown over the map during a trip.
class NavigationView extends StatelessWidget {
  const NavigationView({
    super.key,
    required this.session,
    required this.following,
    required this.nextView,
    required this.onFollow,
    required this.onOverview,
    required this.onView,
    this.onLayers,
    this.satellite = false,
    required this.onExit,
    required this.onStops,
  });

  /// Room the panel at the bottom takes, without the system's own inset.
  static const panelHeight = 104.0;

  final NavigationSession session;

  /// Whether the map moves along with the phone.
  final bool following;

  /// The view that the round button switches to.
  final TripView nextView;
  final VoidCallback onFollow;
  final VoidCallback onOverview;
  final VoidCallback onView;
  final VoidCallback? onLayers;
  final bool satellite;
  final VoidCallback onExit;
  final VoidCallback onStops;

  RouteStop? get _nextStop {
    final travelled = session.progress?.travelled ?? 0;
    return session.route.stops.where((s) => s.at > travelled).firstOrNull;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final inset = MediaQuery.paddingOf(context);
      return Stack(
        children: [
          Positioned(
            top: inset.top + 8,
            left: 12,
            right: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TurnCard(session: session),
                if (_notice case final text?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _Notice(text),
                  ),
                const SizedBox(height: 12),
                if (session.mode.isMotor && !session.arrived)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _SpeedBadge(
                        speed: session.speed,
                        limit: session.speedLimit,
                      ),
                      if (_nextStop case final stop?)
                        _StopSign(
                          kind: stop.kind,
                          metres: stop.at - (session.progress?.travelled ?? 0),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          Positioned(
            right: 14,
            bottom: inset.bottom + panelHeight + 14,
            child: Column(
              children: [
                if (onLayers case final onLayers?) ...[
                  MapButton(
                    icon: Icons.layers_outlined,
                    tooltip: 'Map layers',
                    onPressed: onLayers,
                  ),
                  const SizedBox(height: 10),
                ],
                MapButton(
                  icon: session.muted ? Icons.volume_off : Icons.volume_up,
                  tooltip: session.muted ? 'Turn voice on' : 'Turn voice off',
                  onPressed: session.toggleMuted,
                ),
                const SizedBox(height: 10),
                MapButton(
                  text: nextView.label,
                  tooltip: 'Switch to ${nextView.label}',
                  onPressed: onView,
                ),
                const SizedBox(height: 10),
                MapButton(
                  icon: Icons.route,
                  tooltip: 'See the whole route',
                  onPressed: onOverview,
                ),
              ],
            ),
          ),
          // Between the turn card with its lanes and the round buttons.
          if (!session.arrived)
            Positioned(
              right: 14 + (48 - TripProgressBar.width) / 2,
              top: inset.top + 264,
              bottom: inset.bottom + panelHeight + 250,
              width: TripProgressBar.width,
              child: LayoutBuilder(
                builder: (context, box) => box.maxHeight < 90
                    ? const SizedBox()
                    : Align(
                        alignment: Alignment.bottomCenter,
                        child: SizedBox(
                          height: box.maxHeight.clamp(0, 280),
                          child: TripProgressBar(
                            route: session.route,
                            travelled: session.progress?.travelled ?? 0,
                            before: session.travelledBefore,
                          ),
                        ),
                      ),
              ),
            ),
          Positioned(
            left: 14,
            bottom: inset.bottom + panelHeight + 8,
            child: MapCredit(satellite: satellite),
          ),
          if (!following && !session.arrived)
            Positioned(
              left: 14,
              bottom:
                  inset.bottom +
                  panelHeight +
                  (session.offer == null ? 62 : 200),
              child: FilledButton.icon(
                onPressed: onFollow,
                icon: const Icon(Icons.navigation, size: 20),
                label: const Text('Continue'),
              ),
            ),
          if (session.offer case final offer?)
            Positioned(
              left: 12,
              right: 76,
              bottom: inset.bottom + panelHeight + 62,
              child: _OfferCard(
                offer: offer,
                onTake: session.takeOffer,
                onRefuse: session.refuseOffer,
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _TripPanel(
              session: session,
              bottomInset: inset.bottom,
              onExit: onExit,
              onStops: onStops,
            ),
          ),
        ],
      );
    },
  );

  String? get _notice {
    if (session.arrived) return null;
    if (session.rerouting) return 'Finding a new route…';
    if (session.lost) return 'Waiting for GPS…';
    if ((session.progress?.offRoute ?? false) && session.rerouteError != null) {
      return 'You left the route. ${session.rerouteError}';
    }
    return null;
  }
}

class _TurnCard extends StatelessWidget {
  const _TurnCard({required this.session});

  final NavigationSession session;

  @override
  Widget build(BuildContext context) {
    final step = session.nextStep;
    final progress = session.progress;
    final distance = progress?.toStep ?? step.start;
    final showLanes =
        step.lanes.length > 1 && distance < 800 && !session.arrived;
    return Material(
      color: Theme.of(context).colorScheme.inverseSurface,
      borderRadius: BorderRadius.circular(22),
      elevation: 6,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                Icon(
                  session.arrived ? Icons.flag : turnIcon(step.turn),
                  color: Colors.white,
                  size: 62,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.arrived ? 'Arrived' : formatDistance(distance),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 34,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        session.arrived ? session.destination.name : _towards(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (showLanes)
            Container(
              color: const Color(0xFFDCE2E9),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (i, lane) in step.lanes.indexed) ...[
                    if (i > 0)
                      Container(width: 1.5, height: 26, color: Colors.black12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      child: Icon(
                        laneIcon(lane),
                        size: 32,
                        color: lane.use != 0 ? Colors.black : Colors.black26,
                        semanticLabel: lane.use != 0
                            ? 'Use this lane'
                            : 'Not this lane',
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The road to turn into, or the instruction where that has no name.
  String _towards() {
    final step = session.nextStep;
    if (step.isDestination) return session.nextPlace.name;
    if (step.streets.isEmpty) return step.instruction;
    final exit = step.roundaboutExit;
    final streets = step.streets.take(2).join(' · ');
    return exit == null ? streets : 'Exit $exit · $streets';
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFE8590C),
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Text(text, style: const TextStyle(color: Colors.white)),
    ),
  );
}

class _SpeedBadge extends StatelessWidget {
  const _SpeedBadge({required this.speed, required this.limit});

  final double speed;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fast = limit != null && (speed * 3.6).round() > limit! + 5;
    return Material(
      color: colors.surfaceContainer,
      borderRadius: BorderRadius.circular(34),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Column(
          children: [
            SizedBox(
              width: 58,
              height: 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Counts to the new speed instead of jumping there.
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: speed * 3.6),
                    duration: const Duration(milliseconds: 400),
                    builder: (context, kmh, _) => Text(
                      '${kmh.round()}',
                      style: TextStyle(
                        fontSize: 25,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        color: fast ? pinRed : colors.onSurface,
                      ),
                    ),
                  ),
                  const Text('km/h', style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
            if (limit case final limit?)
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFE0262D), width: 5),
                ),
                child: Text(
                  '$limit',
                  semanticsLabel: 'Speed limit $limit',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TripPanel extends StatelessWidget {
  const _TripPanel({
    required this.session,
    required this.bottomInset,
    required this.onExit,
    required this.onStops,
  });

  final NavigationSession session;
  final double bottomInset;
  final VoidCallback onExit;
  final VoidCallback onStops;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final progress = session.progress;
    final seconds = progress?.secondsLeft ?? session.route.seconds;
    final metres = progress?.metresLeft ?? session.route.length;
    final arrival = TimeOfDay.fromDateTime(
      progress == null
          ? DateTime.now().add(Duration(seconds: seconds.round()))
          : session.arrival,
    );
    return Material(
      color: colors.surface,
      elevation: 12,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: SizedBox(
        height: NavigationView.panelHeight + bottomInset,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 12, bottomInset),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.arrived
                          ? 'You have arrived'
                          : formatDuration(seconds),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      session.arrived
                          ? session.destination.name
                          : '${formatDistance(metres)} • '
                                '${arrival.format(context)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (session.secondsToStop case final toStop?)
                      Text(
                        'Next stop: ${session.nextPlace.name} • '
                        '${formatDuration(toStop)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: colors.primary),
                      ),
                  ],
                ),
              ),
              if (!session.arrived)
                IconButton(
                  tooltip: 'Stops',
                  iconSize: 30,
                  padding: const EdgeInsets.all(14),
                  icon: const Icon(Icons.add_location_alt_outlined),
                  onPressed: onStops,
                ),
              IconButton(
                tooltip: 'End navigation',
                iconSize: 32,
                padding: const EdgeInsets.all(14),
                icon: const Icon(Icons.exit_to_app),
                onPressed: onExit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData turnIcon(Turn turn) => switch (turn) {
  Turn.straight => Icons.straight,
  Turn.slightRight => Icons.turn_slight_right,
  Turn.right => Icons.turn_right,
  Turn.sharpRight => Icons.turn_sharp_right,
  // Traffic keeps left here, so a U-turn goes to the right.
  Turn.uTurn => Icons.u_turn_right,
  Turn.sharpLeft => Icons.turn_sharp_left,
  Turn.left => Icons.turn_left,
  Turn.slightLeft => Icons.turn_slight_left,
  Turn.rampRight => Icons.ramp_right,
  Turn.rampLeft => Icons.ramp_left,
  Turn.forkRight => Icons.fork_right,
  Turn.forkLeft => Icons.fork_left,
  Turn.merge => Icons.merge,
  Turn.roundabout => Icons.roundabout_right,
  Turn.arrive => Icons.flag,
};

IconData laneIcon(RouteLane lane) {
  // Shows the way to go, or for other lanes the first way they lead.
  final way = lane.use != 0 ? lane.use : lane.directions;
  if (way & 2 != 0) return Icons.straight;
  if (way & 8 != 0) return Icons.turn_left;
  if (way & 64 != 0) return Icons.turn_right;
  if (way & 16 != 0) return Icons.turn_slight_left;
  if (way & 32 != 0) return Icons.turn_slight_right;
  if (way & 4 != 0) return Icons.turn_sharp_left;
  if (way & 128 != 0) return Icons.turn_sharp_right;
  if (way & 256 != 0) return Icons.u_turn_right;
  return Icons.straight;
}

/// A green road sign with the distance to the next toll gate or rest area.
class _StopSign extends StatelessWidget {
  const _StopSign({required this.kind, required this.metres});

  final StopKind kind;
  final double metres;

  @override
  Widget build(BuildContext context) {
    final toll = kind == StopKind.toll;
    return Container(
      margin: const EdgeInsets.only(right: 2),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFF128A4A),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white70),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatDistance(metres),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 14),
            if (toll)
              const Text(
                'TOLL',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              )
            else
              const Icon(
                Icons.local_parking,
                color: Colors.white,
                size: 24,
                semanticLabel: 'Rest area',
              ),
          ],
        ),
      ),
    );
  }
}

/// Offers a faster way that came up on the road.
class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.offer,
    required this.onTake,
    required this.onRefuse,
  });

  final RouteOffer offer;
  final VoidCallback onTake;
  final VoidCallback onRefuse;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final route = offer.route;
    return Material(
      color: colors.surface,
      elevation: 6,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${formatDuration(offer.saves)} faster',
              style: const TextStyle(
                color: accentGreen,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              [
                if (route.via.isNotEmpty) 'via ${route.via}',
                formatDistance(route.length),
                if (route.hasToll) 'tolls',
              ].join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: onRefuse,
                    child: const Text('No thanks'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: FilledButton(
                    onPressed: onTake,
                    child: const Text('Take it'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The stops still ahead, inside a sheet.
class TripStops extends StatelessWidget {
  const TripStops({
    super.key,
    required this.session,
    required this.onAdd,
    required this.onRemove,
  });

  final NavigationSession session;
  final VoidCallback onAdd;
  final ValueChanged<Place> onRemove;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) => ListView(
        shrinkWrap: true,
        children: [
          const SectionTitle('Stops'),
          for (final (i, stop) in session.stops.indexed)
            ListTile(
              leading: StopNumber(i + 1),
              title: Text(stop.name),
              trailing: IconButton(
                tooltip: 'Leave out this stop',
                icon: const Icon(Icons.close),
                onPressed: () => onRemove(stop),
              ),
            ),
          ListTile(
            leading: const Icon(Icons.place, color: pinRed),
            title: Text(session.destination.name),
          ),
          if (session.stops.length < TripPlanner.mostStops)
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('Add a stop'),
              subtitle: const Text('It becomes the next stop'),
              onTap: onAdd,
            ),
        ],
      ),
    ),
  );
}
