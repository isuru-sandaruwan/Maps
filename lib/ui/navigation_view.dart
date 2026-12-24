import 'package:material_ui/material_ui.dart';

import '../models/place.dart';
import '../models/trip_route.dart';
import '../services/navigation_session.dart';
import 'theme.dart';
import 'widgets.dart';

/// Everything shown over the map during a trip.
class NavigationView extends StatelessWidget {
  const NavigationView({
    super.key,
    required this.session,
    required this.following,
    required this.tilted,
    required this.onFollow,
    required this.onOverview,
    required this.onTilt,
    required this.onExit,
  });

  /// Room the panel at the bottom takes, without the system's own inset.
  static const panelHeight = 104.0;

  final NavigationSession session;

  /// Whether the map moves along with the phone.
  final bool following;
  final bool tilted;
  final VoidCallback onFollow;
  final VoidCallback onOverview;
  final VoidCallback onTilt;
  final VoidCallback onExit;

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
                  _SpeedBadge(speed: session.speed, limit: session.speedLimit),
              ],
            ),
          ),
          Positioned(
            right: 14,
            bottom: inset.bottom + panelHeight + 14,
            child: Column(
              children: [
                MapButton(
                  icon: session.muted ? Icons.volume_off : Icons.volume_up,
                  tooltip: session.muted ? 'Turn voice on' : 'Turn voice off',
                  onPressed: session.toggleMuted,
                ),
                const SizedBox(height: 10),
                MapButton(
                  text: tilted ? '2D' : '3D',
                  tooltip: tilted ? 'Switch to 2D' : 'Switch to 3D',
                  onPressed: onTilt,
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
          Positioned(
            left: 14,
            bottom: inset.bottom + panelHeight + 8,
            child: const MapCredit(),
          ),
          if (!following && !session.arrived)
            Positioned(
              left: 14,
              bottom: inset.bottom + panelHeight + 34,
              child: FilledButton.icon(
                onPressed: onFollow,
                icon: const Icon(Icons.navigation, size: 20),
                label: const Text('Continue'),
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

const _black = Color(0xFF1B1C20);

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
      color: _black,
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
                  session.arrived ? Icons.flag : stepIcon(step.type),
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
    if (step.isDestination || step.streets.isEmpty) return step.instruction;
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
    final kmh = (speed * 3.6).round();
    final fast = limit != null && kmh > limit! + 5;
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
                  Text(
                    '$kmh',
                    style: TextStyle(
                      fontSize: 25,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: fast ? pinRed : colors.onSurface,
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
  });

  final NavigationSession session;
  final double bottomInset;
  final VoidCallback onExit;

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
                  ],
                ),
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

/// The arrow for one of Valhalla's manoeuvre numbers.
IconData stepIcon(int type) => switch (type) {
  4 || 5 || 6 => Icons.flag,
  9 => Icons.turn_slight_right,
  10 => Icons.turn_right,
  11 => Icons.turn_sharp_right,
  12 => Icons.u_turn_right,
  13 => Icons.u_turn_left,
  14 => Icons.turn_sharp_left,
  15 => Icons.turn_left,
  16 => Icons.turn_slight_left,
  18 || 20 => Icons.ramp_right,
  19 || 21 => Icons.ramp_left,
  23 => Icons.fork_right,
  24 => Icons.fork_left,
  25 || 37 || 38 => Icons.merge,
  26 || 27 => Icons.roundabout_right,
  28 || 29 => Icons.directions_boat,
  _ => Icons.straight,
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
