import 'package:material_ui/material_ui.dart';

import '../models/place.dart';
import '../services/google_maps.dart';
import '../services/library.dart';
import 'open_link.dart';
import 'theme.dart';
import 'widgets.dart';

/// Choosing where to go and how, inside the bottom panel. The trip itself
/// runs in Google Maps, which has live traffic.
class RoutesPage extends StatefulWidget {
  const RoutesPage({super.key, required this.library, required this.onChoose});

  final Library library;

  /// Asks for a place by searching, then passes it on.
  final ValueChanged<ValueChanged<Place>> onChoose;

  @override
  State<RoutesPage> createState() => _RoutesPageState();
}

class _RoutesPageState extends State<RoutesPage> {
  Place? _to;
  TravelMode _mode = TravelMode.driving;
  bool _avoidTolls = false;
  bool _avoidHighways = false;

  static const _icons = {
    TravelMode.driving: Icons.directions_car,
    TravelMode.motorcycle: Icons.two_wheeler,
    TravelMode.transit: Icons.directions_bus,
    TravelMode.walking: Icons.directions_walk,
  };

  void _set(Place place) {
    widget.library.addRecent(place);
    if (mounted) setState(() => _to = place);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final library = widget.library;
    final to = _to;
    final byRoad =
        _mode == TravelMode.driving || _mode == TravelMode.motorcycle;
    final shortcuts = <String, Place>{};
    for (final place in [?library.home, ?library.work, ...library.recent]) {
      shortcuts.putIfAbsent(place.id, () => place);
    }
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
                ListTile(
                  leading: const Icon(Icons.place, color: pinRed),
                  title: Text(
                    to?.name ?? 'Choose where to go',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: to == null ? colors.onSurfaceVariant : null,
                    ),
                  ),
                  trailing: const Icon(Icons.search),
                  onTap: () => widget.onChoose(_set),
                ),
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
        if (byRoad)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Avoid tolls'),
                  selected: _avoidTolls,
                  onSelected: (on) => setState(() => _avoidTolls = on),
                ),
                FilterChip(
                  label: const Text('Avoid highways'),
                  selected: _avoidHighways,
                  onSelected: (on) => setState(() => _avoidHighways = on),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            icon: const Icon(Icons.navigation),
            label: const Text('Start in Google Maps'),
            onPressed: to == null
                ? null
                : () => openLink(
                    context,
                    GoogleMapsLink.navigate(
                      to,
                      mode: _mode,
                      avoidTolls: byRoad && _avoidTolls,
                      avoidHighways: byRoad && _avoidHighways,
                    ),
                  ),
          ),
        ),
        for (final place in shortcuts.values.take(6))
          PlaceTile(
            place: place,
            icon: place.id == library.home?.id
                ? Icons.home_outlined
                : place.id == library.work?.id
                ? Icons.work_outline
                : Icons.history,
            onTap: () => _set(place),
          ),
      ],
    );
  }

  Widget _modeButton(TravelMode mode, ColorScheme colors) {
    final chosen = mode == _mode;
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
            onTap: () => setState(() => _mode = mode),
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
