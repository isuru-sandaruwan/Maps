import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/place.dart';
import '../services/google_maps.dart';
import '../services/library.dart';
import 'open_link.dart';

/// What the bottom panel shows for a selected place.
class PlaceDetails extends StatelessWidget {
  const PlaceDetails({
    super.key,
    required this.place,
    required this.library,
    required this.loading,
    required this.onClose,
    required this.onNavigate,
    this.distance,
  });

  final Place place;
  final Library library;

  /// True while phone, website and opening hours are being looked up.
  final bool loading;
  final VoidCallback onClose;
  final VoidCallback onNavigate;
  final double? distance;

  void _share() {
    final at =
        '${place.latitude.toStringAsFixed(5)}/${place.longitude.toStringAsFixed(5)}';
    final link = Uri.https('www.openstreetmap.org', '/', {
      'mlat': place.latitude.toStringAsFixed(5),
      'mlon': place.longitude.toStringAsFixed(5),
    }).replace(fragment: 'map=17/$at');
    SharePlus.instance.share(ShareParams(text: '${place.name}\n$link'));
  }

  static String _webAddress(String site) =>
      site.startsWith(RegExp('https?://')) ? site : 'https://$site';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final saved = library.isSaved(place);
    final facts = [
      if (place.kind.isNotEmpty) place.kind,
      if (distance != null) '${formatDistance(distance!)} away',
    ].join(' · ');
    // A phone tag can hold several numbers, separated by semicolons.
    final phone = place.phone?.split(';').first.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      place.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (facts.isNotEmpty)
                      Text(
                        facts,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(
            children: [
              _Action(
                icon: Icons.navigation,
                label: 'Navigate',
                filled: true,
                onTap: onNavigate,
              ),
              _Action(
                icon: saved ? Icons.star : Icons.star_border,
                label: saved ? 'Saved' : 'Save',
                onTap: () => library.toggleSaved(place),
              ),
              _Action(icon: Icons.share, label: 'Share', onTap: _share),
              if (phone != null)
                _Action(
                  icon: Icons.call,
                  label: 'Call',
                  onTap: () => openLink(
                    context,
                    Uri(
                      scheme: 'tel',
                      path: phone.replaceAll(RegExp(r'[^0-9+]'), ''),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 2,
          child: loading ? const LinearProgressIndicator() : null,
        ),
        if (place.address.isNotEmpty)
          _Fact(Icons.place_outlined, place.address),
        if (place.openingHours case final hours?)
          _Fact(
            Icons.schedule,
            hours.replaceAll(';', '\n').replaceAll('\n ', '\n'),
          ),
        if (phone != null) _Fact(Icons.call_outlined, phone),
        if (Uri.tryParse(_webAddress(place.website ?? '')) case final site?
            when place.website != null)
          _Link(Icons.language, place.website!, site),
        _Fact(
          Icons.my_location,
          '${place.latitude.toStringAsFixed(5)}, '
          '${place.longitude.toStringAsFixed(5)}',
        ),
        const Divider(),
        _Link(
          Icons.reviews_outlined,
          'Reviews and photos in Google Maps',
          GoogleMapsLink.reviews(place),
        ),
        _Link(
          Icons.streetview,
          'Street View in Google Maps',
          GoogleMapsLink.streetView(place),
        ),
        const Divider(),
        _SetAs(
          icon: Icons.home_outlined,
          label: 'Home',
          isSet: library.home?.id == place.id,
          onChanged: (on) => library.setHome(on ? place : null),
        ),
        _SetAs(
          icon: Icons.work_outline,
          label: 'Work',
          isSet: library.work?.id == place.id,
          onChanged: (on) => library.setWork(on ? place : null),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = filled ? colors.onPrimary : colors.onSurface;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: filled ? colors.primary : colors.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                children: [
                  Icon(icon, color: ink, size: 22),
                  const SizedBox(height: 3),
                  Text(label, style: TextStyle(color: ink, fontSize: 12.5)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    leading: Icon(icon, size: 22),
    title: SelectableText(text, style: const TextStyle(fontSize: 15)),
  );
}

class _Link extends StatelessWidget {
  const _Link(this.icon, this.text, this.uri);

  final IconData icon;
  final String text;
  final Uri uri;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    leading: Icon(icon, size: 22),
    title: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 15),
    ),
    trailing: const Icon(Icons.open_in_new, size: 18),
    onTap: () => openLink(context, uri),
  );
}

class _SetAs extends StatelessWidget {
  const _SetAs({
    required this.icon,
    required this.label,
    required this.isSet,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool isSet;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    dense: true,
    secondary: Icon(icon, size: 22),
    title: Text('This is $label', style: const TextStyle(fontSize: 15)),
    value: isSet,
    onChanged: onChanged,
  );
}
