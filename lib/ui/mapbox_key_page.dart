import 'package:material_ui/material_ui.dart';

import '../services/library.dart';
import 'open_link.dart';

/// Asks for the person's own Mapbox key, which the map and routes need.
class MapboxKeyPage extends StatefulWidget {
  const MapboxKeyPage({super.key, required this.library});

  final Library library;

  @override
  State<MapboxKeyPage> createState() => _MapboxKeyPageState();
}

class _MapboxKeyPageState extends State<MapboxKeyPage> {
  static final _keys = Uri.parse(
    'https://console.mapbox.com/account/access-tokens/',
  );

  final _text = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final key = _text.text.trim();
    final problem = key.startsWith('sk.')
        ? 'That is a secret key. Use the public one, which starts with pk.'
        : !RegExp(r'^pk\.[\w-]+\.[\w-]+$').hasMatch(key)
        ? 'A public key starts with pk. and has no spaces. Copy all of it.'
        : null;
    setState(() => _problem = problem);
    if (problem != null) return;
    widget.library.mapboxKey = key;
    if (Navigator.canPop(context)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your Mapbox key')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'The map, live traffic and routes come from Mapbox, with your own '
            'free account. Sign in at Mapbox, copy the default public token, '
            'and paste it here. It stays on this phone.',
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Open my Mapbox keys'),
              onPressed: () => openLink(context, _keys),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _text,
            autocorrect: false,
            enableSuggestions: false,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: 'Public key (starts with pk.)',
              border: const OutlineInputBorder(),
              errorText: _problem,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: _save,
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
