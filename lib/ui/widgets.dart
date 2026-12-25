import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../color_theme.dart';
import '../map_style.dart';
import '../models/place.dart';
import '../services/library.dart';
import 'open_link.dart';

/// A round floating button on the map.
class MapButton extends StatelessWidget {
  const MapButton({
    super.key,
    this.icon,
    this.text,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData? icon;

  /// Shown when there is no [icon].
  final String? text;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainer,
      shape: const CircleBorder(),
      elevation: 3,
      shadowColor: Colors.black45,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        iconSize: 23,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        color: active ? colors.primary : colors.onSurface,
        icon: icon != null
            ? Icon(icon)
            : Text(
                text ?? '',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: active ? colors.primary : colors.onSurface,
                ),
              ),
      ),
    );
  }
}

/// The credit that the map data's licence asks for.
class MapCredit extends StatelessWidget {
  const MapCredit({super.key, this.satellite = false});

  /// Whether satellite images are on the map, which have their own makers.
  final bool satellite;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () =>
        openLink(context, Uri.parse('https://www.openstreetmap.org/copyright')),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '© OpenStreetMap, OpenMapTiles, Mapbox${satellite ? ', Maxar' : ''}',
        style: const TextStyle(fontSize: 10),
      ),
    ),
  );
}

/// One of a few large choices next to each other.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.icon,
    required this.text,
    required this.chosen,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = chosen ? colors.primary : colors.onSurface;
    return Semantics(
      selected: chosen,
      button: true,
      child: Material(
        color: chosen
            ? colors.primary.withValues(alpha: 0.12)
            : colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: chosen ? colors.primary : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                Icon(icon, size: 28, color: color),
                const SizedBox(height: 6),
                Text(
                  text,
                  style: TextStyle(fontWeight: FontWeight.w600, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The colour themes, each as a small picture of its map.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key, required this.library});

  final Library library;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      children: [
        for (var i = 0; i < ColorTheme.values.length; i += 4)
          Row(
            children: [
              for (final theme in ColorTheme.values.skip(i).take(4))
                Expanded(
                  child: _ThemeSwatch(
                    theme: theme,
                    chosen: theme == library.colorTheme,
                    onTap: () => library.colorTheme = theme,
                  ),
                ),
            ],
          ),
      ],
    ),
  );
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.chosen,
    required this.onTap,
  });

  final ColorTheme theme;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final night = colors.brightness == Brightness.dark;
    final accent = Color(theme.panels(night: night).accent);
    return Semantics(
      selected: chosen,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              Container(
                width: 58,
                height: 58,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(
                    color: chosen ? colors.primary : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CustomPaint(
                    painter: _TinyMap(theme.map(night: night), accent),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                theme.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: chosen ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Land, a park, water, two roads and a dot in the theme's main colour.
class _TinyMap extends CustomPainter {
  const _TinyMap(this.map, this.accent);

  final MapPalette map;
  final Color accent;

  static Color _color(String hex) =>
      Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    void line(Offset a, Offset b, String color, double width) =>
        canvas.drawLine(
          a,
          b,
          Paint()
            ..color = _color(color)
            ..strokeWidth = width,
        );
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = _color(map.land))
      ..drawRect(
        Rect.fromLTWH(0, 0, w * 0.42, h * 0.4),
        Paint()..color = _color(map.green),
      )
      ..drawCircle(Offset(w, h), w * 0.48, Paint()..color = _color(map.water));
    line(Offset(0, h * 0.72), Offset(w, h * 0.2), map.roadCasing, 8);
    line(Offset(0, h * 0.72), Offset(w, h * 0.2), map.road, 6);
    line(Offset(w * 0.3, 0), Offset(w * 0.62, h), map.mainRoadCasing, 7);
    line(Offset(w * 0.3, 0), Offset(w * 0.62, h), map.mainRoad, 5);
    canvas
      ..drawCircle(Offset(w / 2, h / 2), 9, Paint()..color = Colors.white)
      ..drawCircle(Offset(w / 2, h / 2), 7, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_TinyMap old) => old.map != map || old.accent != accent;
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// The categories as coloured round icons, five to a row.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({super.key, required this.onTap, this.rows = 2});

  final ValueChanged<PlaceCategory> onTap;
  final int rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Column(
      children: [
        for (var row = 0; row < rows; row++)
          Row(
            children: [
              for (final category in PlaceCategory.all.skip(row * 5).take(5))
                Expanded(child: _item(context, category)),
            ],
          ),
      ],
    ),
  );

  Widget _item(BuildContext context, PlaceCategory category) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () => onTap(category),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Icon(category.icon, color: category.color, size: 34),
          const SizedBox(height: 6),
          Text(
            category.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class PlaceTile extends StatelessWidget {
  const PlaceTile({
    super.key,
    required this.place,
    required this.onTap,
    this.icon = Icons.place_outlined,
    this.distance,
    this.trailing,
  });

  final Place place;
  final VoidCallback onTap;
  final IconData icon;
  final double? distance;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final detail = [
      place.kind,
      place.address,
    ].where((s) => s.isNotEmpty).join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: CircleAvatar(
        radius: 19,
        backgroundColor: colors.onSurface.withValues(alpha: 0.06),
        child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
      ),
      title: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: detail.isEmpty
          ? null
          : Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing:
          trailing ??
          (distance == null
              ? null
              : Text(
                  formatDistance(distance!),
                  style: TextStyle(color: colors.onSurfaceVariant),
                )),
      onTap: onTap,
    );
  }
}

/// Home and Work side by side, for one-tap access.
class FrequentPlaces extends StatelessWidget {
  const FrequentPlaces({
    super.key,
    required this.home,
    required this.work,
    required this.onHome,
    required this.onWork,
  });

  final Place? home;
  final Place? work;
  final VoidCallback onHome;
  final VoidCallback onWork;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            _side('Home', Icons.home, const Color(0xFFFF9500), home, onHome),
            const VerticalDivider(width: 1, indent: 14, endIndent: 14),
            _side('Work', Icons.work, const Color(0xFF1A8FD8), work, onWork),
          ],
        ),
      ),
    ),
  );

  Widget _side(
    String label,
    IconData icon,
    Color color,
    Place? place,
    VoidCallback onTap,
  ) => Expanded(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      horizontalTitleGap: 10,
      leading: Icon(icon, color: color, size: 26),
      title: Text(label, style: const TextStyle(fontSize: 17)),
      subtitle: Text(
        place?.name ?? 'Touch to set',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: onTap,
    ),
  );
}

/// A short message with an icon, for empty lists and errors.
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: muted),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// The number of a stop, as it stands on the map.
class StopNumber extends StatelessWidget {
  const StopNumber(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 12,
    backgroundColor: const Color(0xFFE8590C),
    child: Text(
      '$number',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
