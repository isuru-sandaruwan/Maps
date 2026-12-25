import 'package:material_ui/material_ui.dart';

import '../models/place.dart';
import '../models/trip_route.dart';
import '../services/library.dart';
import '../services/trip_planner.dart';
import 'theme.dart';
import 'widgets.dart';

/// Choosing where to go, how, and by which route, inside the bottom panel.
class RoutesPage extends StatelessWidget {
  const RoutesPage({
    super.key,
    required this.planner,
    required this.library,
    required this.onChoose,
    required this.onStart,
  });

  final TripPlanner planner;
  final Library library;

  /// Asks for a place by searching, then passes it on.
  final ValueChanged<ValueChanged<Place>> onChoose;
  final VoidCallback onStart;

  static const _icons = {
    TravelMode.driving: Icons.directions_car,
    TravelMode.motorcycle: Icons.two_wheeler,
    TravelMode.cycling: Icons.directions_bike,
    TravelMode.walking: Icons.directions_walk,
  };

  void _goTo(Place place) {
    library.addRecent(place);
    planner.plan(to: place);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: planner,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final to = planner.destination;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Material(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  const ListTile(
                    dense: true,
                    leading: Icon(Icons.my_location, color: accentGreen),
                    title: Text('My location', style: TextStyle(fontSize: 16)),
                  ),
                  const Divider(height: 1, indent: 56),
                  if (planner.stops.isNotEmpty)
                    _placeList()
                  else
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.place, color: pinRed),
                      title: Text(
                        to?.name ?? 'Choose where to go',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: to == null ? colors.onSurfaceVariant : null,
                        ),
                      ),
                      trailing: to == null
                          ? const Icon(Icons.search)
                          : IconButton(
                              tooltip: 'Clear destination',
                              icon: const Icon(Icons.close, size: 20),
                              onPressed: planner.clear,
                            ),
                      onTap: () => onChoose(_goTo),
                    ),
                  if (to != null &&
                      planner.stops.length < TripPlanner.mostStops) ...[
                    const Divider(height: 1, indent: 56),
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.add_circle_outline),
                      title: const Text(
                        'Add stop',
                        style: TextStyle(fontSize: 16),
                      ),
                      onTap: () => onChoose((place) {
                        library.addRecent(place);
                        planner.addStop(place);
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                for (final mode in TravelMode.values)
                  Expanded(child: _modeButton(mode, colors)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (to == null) ..._shortcuts() else ..._found(context, colors, to),
        ],
      );
    },
  );

  /// The stops and the destination, which can be dragged into another order.
  Widget _placeList() => ReorderableListView(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    buildDefaultDragHandles: false,
    onReorderItem: planner.movePlace,
    children: [
      for (final (i, place) in planner.places.indexed)
        ListTile(
          key: ValueKey('$i ${place.id}'),
          dense: true,
          leading: i == planner.places.length - 1
              ? const Icon(Icons.place, color: pinRed)
              : StopNumber(i + 1),
          title: Text(
            place.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Remove ${place.name}',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => planner.removePlace(i),
              ),
              ReorderableDragStartListener(
                index: i,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.drag_handle, semanticLabel: 'Move'),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  List<Widget> _shortcuts() {
    final places = <String, Place>{};
    for (final place in [?library.home, ?library.work, ...library.recent]) {
      places.putIfAbsent(place.id, () => place);
    }
    return [
      for (final place in places.values.take(8))
        PlaceTile(
          place: place,
          icon: place.id == library.home?.id
              ? Icons.home_outlined
              : place.id == library.work?.id
              ? Icons.work_outline
              : Icons.history,
          onTap: () => _goTo(place),
        ),
    ];
  }

  List<Widget> _found(BuildContext context, ColorScheme colors, Place to) => [
    if (planner.loading)
      const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
    if (planner.error case final error?)
      MessageView(
        icon: Icons.wrong_location_outlined,
        text: error,
        action: 'Try again',
        onAction: planner.plan,
      ),
    if (planner.route != null) ...[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, route) in planner.routes.indexed)
                Expanded(child: _routeCard(colors, i, route)),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.navigation),
          label: const Text('Start'),
          onPressed: onStart,
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Text(
          !planner.mode.isMotor
              ? 'Times are estimates.'
              : planner.route!.hasTraffic
              ? 'Times include the traffic now.'
              : 'Mapbox has no live traffic for this route right now.',
          style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
        ),
      ),
    ],
    if (planner.mode.isMotor)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Avoid tolls'),
              selected: planner.avoidTolls,
              onSelected: (on) => planner.plan(withoutTolls: on),
            ),
            FilterChip(
              label: const Text('Avoid highways'),
              selected: planner.avoidHighways,
              onSelected: (on) => planner.plan(withoutHighways: on),
            ),
          ],
        ),
      ),
  ];

  /// Clearly slower than on a usual day at this time.
  static bool _delayed(TripRoute route) =>
      route.usualSeconds != null && route.seconds > route.usualSeconds! + 180;

  Widget _routeCard(ColorScheme colors, int index, TripRoute route) {
    final chosen = index == planner.selected;
    final notes = [
      if (_delayed(route)) 'usually ${formatDuration(route.usualSeconds!)}',
      if (route.via.isNotEmpty) 'via ${route.via}',
      if (route.hasToll) 'tolls',
      if (route.hasFerry) 'ferry',
    ].join(' · ');
    return Semantics(
      selected: chosen,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: colors.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              width: 2,
              color: chosen ? colors.primary : Colors.transparent,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => planner.select(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatDuration(route.seconds),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: _delayed(route)
                          ? const Color(0xFFD23B2A)
                          : chosen
                          ? colors.primary
                          : null,
                    ),
                  ),
                  Text(formatDistance(route.length)),
                  Text(
                    notes,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeButton(TravelMode mode, ColorScheme colors) {
    final chosen = mode == planner.mode;
    final ink = chosen ? colors.primary : colors.onSurfaceVariant;
    return Semantics(
      selected: chosen,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: chosen
              ? colors.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => planner.plan(by: mode),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Icon(_icons[mode], color: ink),
                  Text(
                    mode.label,
                    maxLines: 1,
                    style: TextStyle(fontSize: 12, color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
