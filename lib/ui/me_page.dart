import 'package:material_ui/material_ui.dart';

import '../models/place.dart';
import '../services/library.dart';
import 'mapbox_key_page.dart';
import 'widgets.dart';

/// Home, Work, saved places and settings, inside the bottom panel.
class MePage extends StatelessWidget {
  const MePage({
    super.key,
    required this.library,
    required this.onPlace,
    required this.onChoose,
  });

  final Library library;
  final ValueChanged<Place> onPlace;

  /// Asks for a place by searching, then passes it to the given setter.
  final void Function(String label, ValueChanged<Place> set) onChoose;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('My places'),
      _shortcut('Home', Icons.home_outlined, library.home, library.setHome),
      _shortcut('Work', Icons.work_outline, library.work, library.setWork),
      const SectionTitle('Saved'),
      if (library.saved.isEmpty)
        const MessageView(
          icon: Icons.star_border,
          text: 'Open a place and tap Save to keep it here.',
        ),
      for (final place in library.saved)
        PlaceTile(
          place: place,
          icon: Icons.star,
          onTap: () => onPlace(place),
          trailing: IconButton(
            tooltip: 'Remove ${place.name}',
            icon: const Icon(Icons.close, size: 20),
            onPressed: () => library.toggleSaved(place),
          ),
        ),
      const SectionTitle('Appearance'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Automatic')),
            ButtonSegment(value: ThemeMode.light, label: Text('Day')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Night')),
          ],
          selected: {library.themeMode},
          onSelectionChanged: (s) => library.themeMode = s.first,
        ),
      ),
      const SizedBox(height: 14),
      ThemePicker(library: library),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: const Icon(Icons.key_outlined),
        title: const Text('Mapbox key'),
        subtitle: const Text('Change it if the map or routes stop working'),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => MapboxKeyPage(library: library)),
        ),
      ),
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: const Icon(Icons.info_outline),
        title: const Text('Map data and licences'),
        onTap: () => showLicensePage(
          context: context,
          applicationName: 'Maps',
          applicationLegalese:
              'Map data © OpenStreetMap contributors, available under the '
              'Open Database Licence: openstreetmap.org/copyright\n'
              'Map tiles © OpenMapTiles, served by OpenFreeMap.\n'
              'Search by Photon. Nearby places by Overpass API.\n'
              'Map engine, routes and live traffic © Mapbox.\n'
              'Satellite images © Mapbox, © Maxar.',
        ),
      ),
    ],
  );

  Widget _shortcut(
    String label,
    IconData icon,
    Place? place,
    ValueChanged<Place?> set,
  ) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    leading: Icon(icon),
    title: Text(label),
    subtitle: Text(
      place?.name ?? 'Tap to set',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: place == null
        ? null
        : IconButton(
            tooltip: 'Change $label',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => onChoose(label, set),
          ),
    onTap: () => place == null ? onChoose(label, set) : onPlace(place),
  );
}
