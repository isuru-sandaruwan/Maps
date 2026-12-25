import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/place.dart';
import '../models/trip_route.dart';
import '../services/library.dart';
import '../services/place_service.dart';
import 'widgets.dart';

/// Full-screen search. Pops with the chosen [Place] or [PlaceCategory].
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.library,
    required this.places,
    required this.latitude,
    required this.longitude,
    this.from,
    this.hint = 'Search places and addresses',
    this.placesOnly = false,
  });

  final Library library;
  final PlaceService places;

  /// Results near this point come first.
  final double latitude;
  final double longitude;

  /// Where distances are measured from: the phone's location, when known.
  final GeoPoint? from;
  final String hint;

  /// Hides the categories, for choosing one place such as Home.
  final bool placesOnly;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _text = TextEditingController();
  Timer? _delay;
  int _request = 0;
  bool _loading = false;
  String? _error;
  List<Place>? _found;

  @override
  void dispose() {
    _delay?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _delay?.cancel();
    _request++; // Answers to earlier text are now out of date.
    if (text.trim().length < 2) {
      setState(() {
        _found = null;
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    _delay = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    _delay?.cancel();
    if (_text.text.trim().isEmpty) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    List<Place>? found;
    String? error;
    try {
      found = await widget.places.search(
        _text.text,
        widget.latitude,
        widget.longitude,
      );
    } on PlaceServiceException catch (e) {
      error = e.message;
    }
    if (!mounted || request != _request) return;
    setState(() {
      _found = found;
      _error = error;
      _loading = false;
    });
  }

  void _choose(Object choice) => Navigator.pop(context, choice);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _text,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  hintText: widget.hint,
                  filled: true,
                  fillColor: colors.surfaceContainer,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.pop(context),
                  ),
                  suffixIcon: _text.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _text.clear();
                            _onChanged('');
                          },
                        ),
                ),
              ),
            ),
            SizedBox(
              height: 2,
              child: _loading ? const LinearProgressIndicator() : null,
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_error case final error?) {
      return MessageView(
        icon: Icons.cloud_off,
        text: error,
        action: 'Try again',
        onAction: _search,
      );
    }
    final found = _found;
    if (found == null) return _suggestions();
    if (found.isEmpty) {
      return const MessageView(
        icon: Icons.search_off,
        text: 'Nothing found. Check the spelling or add a town.',
      );
    }
    return ListView(
      children: [
        for (final place in found)
          PlaceTile(
            place: place,
            distance: place.distanceTo(
              widget.from?.latitude ?? widget.latitude,
              widget.from?.longitude ?? widget.longitude,
            ),
            onTap: () => _choose(place),
          ),
      ],
    );
  }

  Widget _suggestions() => ListenableBuilder(
    listenable: widget.library,
    builder: (context, _) => ListView(
      children: [
        if (!widget.placesOnly) ...[
          const SectionTitle('Nearby'),
          CategoryGrid(onTap: _choose),
        ],
        if (widget.library.recent.isNotEmpty) ...[
          SectionTitle(
            'Recent',
            trailing: TextButton(
              onPressed: widget.library.clearRecent,
              child: const Text('Clear'),
            ),
          ),
          for (final place in widget.library.recent)
            PlaceTile(
              place: place,
              icon: Icons.history,
              onTap: () => _choose(place),
            ),
        ],
      ],
    ),
  );
}
