import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../map_style.dart';
import '../models/category.dart';
import '../models/place.dart';
import '../services/google_maps.dart';
import '../services/library.dart';
import '../services/place_service.dart';
import 'map_view.dart';
import 'me_page.dart';
import 'open_link.dart';
import 'place_details.dart';
import 'routes_page.dart';
import 'search_screen.dart';
import 'theme.dart';
import 'widgets.dart';

enum _Tab { explore, routes, me }

/// The map with a draggable panel and the three tabs over it.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.library,
    required this.places,
    this.showMap = true,
  });

  final Library library;
  final PlaceService places;
  final bool showMap;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _low = 0.2, _middle = 0.4, _high = 0.88;

  final _map = GlobalKey<MapViewState>();
  final _sheet = DraggableScrollableController();
  final _sheetSize = ValueNotifier<double>(_middle);

  _Tab _tab = _Tab.explore;
  Place? _selected;
  bool _loadingDetails = false;
  int _request = 0;

  PlaceCategory? _category;
  List<Place> _results = const [];
  bool _loadingResults = false;
  String? _resultsError;

  bool _showLocation = false;
  bool _tilted = false;
  ({double latitude, double longitude})? _me;

  ({double latitude, double longitude}) get _centre =>
      _map.currentState?.centre ??
      (latitude: Config.startLatitude, longitude: Config.startLongitude);

  @override
  void initState() {
    super.initState();
    if (widget.showMap) unawaited(_showLocationIfAllowed());
  }

  @override
  void dispose() {
    _sheet.dispose();
    _sheetSize.dispose();
    super.dispose();
  }

  // Location ----------------------------------------------------------------

  /// Shows the blue dot at start only if permission was given before, so the
  /// app doesn't open with a permission question.
  Future<void> _showLocationIfAllowed() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        await _goToMe();
      }
    } on Exception {
      // The location button reports problems when it is pressed.
    }
  }

  Future<void> _goToMe() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        _say(
          'Location is off for this app.',
          action: SnackBarAction(
            label: 'Settings',
            onPressed: Geolocator.openAppSettings,
          ),
        );
        return;
      }
      if (permission == LocationPermission.denied) {
        _say('Allow location to see where you are on the map.');
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        _say(
          'Location is turned off on this phone.',
          action: SnackBarAction(
            label: 'Turn on',
            onPressed: Geolocator.openLocationSettings,
          ),
        );
        return;
      }
      if (!mounted) return;
      setState(() => _showLocation = true);
      final position =
          await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 20),
            ),
          );
      if (!mounted) return;
      setState(
        () =>
            _me = (latitude: position.latitude, longitude: position.longitude),
      );
      await _map.currentState?.moveTo(
        position.latitude,
        position.longitude,
        zoom: 16,
      );
    } on Exception {
      _say('Your location could not be found. Try again outdoors.');
    }
  }

  void _say(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
  }

  // Places ------------------------------------------------------------------

  void _setSheet(double size) {
    if (_sheet.isAttached) {
      _sheet.animateTo(
        size,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _openPlace(Place place, {bool move = true}) async {
    final request = ++_request;
    widget.library.addRecent(place);
    setState(() {
      _selected = place;
      _loadingDetails = true;
    });
    _setSheet(_middle);
    if (move) {
      unawaited(_map.currentState?.moveTo(place.latitude, place.longitude));
    }
    var detailed = place;
    try {
      if (place.address.isEmpty) {
        final near = await widget.places.reverse(
          place.latitude,
          place.longitude,
        );
        if (near != null) detailed = _withAddress(place, near);
      }
      detailed = await widget.places.details(detailed);
    } on PlaceServiceException {
      // What is already known about the place still shows.
    }
    if (!mounted || request != _request) return;
    setState(() {
      _selected = detailed;
      _loadingDetails = false;
    });
  }

  /// [place] with the address of the thing mapped nearest to it. When that
  /// thing is the place itself, its details can be looked up as well.
  static Place _withAddress(Place place, Place near) {
    if (near.name.toLowerCase() == place.name.toLowerCase()) {
      return place.withDetailsFrom(near);
    }
    return Place(
      name: place.name,
      latitude: place.latitude,
      longitude: place.longitude,
      kind: place.kind,
      address: near.address.isEmpty ? near.name : near.address,
      osmType: place.osmType,
      osmId: place.osmId,
    );
  }

  void _dropPin(double latitude, double longitude) => unawaited(
    _openPlace(
      Place(name: 'Dropped pin', latitude: latitude, longitude: longitude),
      move: false,
    ),
  );

  void _closePlace() {
    _request++;
    setState(() => _selected = null);
  }

  Future<void> _openCategory(PlaceCategory category) async {
    final request = ++_request;
    setState(() {
      _tab = _Tab.explore;
      _selected = null;
      _category = category;
      _results = const [];
      _resultsError = null;
      _loadingResults = true;
    });
    _setSheet(_middle);
    List<Place> results = const [];
    String? error;
    try {
      final centre = _centre;
      results = await widget.places.nearby(
        category,
        centre.latitude,
        centre.longitude,
      );
    } on PlaceServiceException catch (e) {
      error = e.message;
    }
    // Opening one place must not lose the list that was still loading.
    if (!mounted || _category != category) return;
    setState(() {
      _results = results;
      _resultsError = error;
      _loadingResults = false;
    });
    if (request == _request) {
      final height = MediaQuery.sizeOf(context).height * _middle;
      unawaited(_map.currentState?.fit(results.take(15).toList(), height));
    }
  }

  void _closeCategory() => setState(() {
    _category = null;
    _results = const [];
  });

  Future<Object?> _pushSearch({String? hint, bool placesOnly = false}) {
    final centre = _centre;
    return Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          library: widget.library,
          places: widget.places,
          latitude: centre.latitude,
          longitude: centre.longitude,
          hint: hint ?? 'Search places and addresses',
          placesOnly: placesOnly,
        ),
      ),
    );
  }

  Future<void> _search() async {
    final choice = await _pushSearch();
    if (!mounted) return;
    if (choice is Place) {
      _closeCategory();
      setState(() => _tab = _Tab.explore);
      await _openPlace(choice);
    } else if (choice is PlaceCategory) {
      await _openCategory(choice);
    }
  }

  Future<void> _choosePlace(String hint, ValueChanged<Place> set) async {
    final choice = await _pushSearch(hint: hint, placesOnly: true);
    if (choice is Place) set(choice);
  }

  void _chooseFor(String label, ValueChanged<Place> set) =>
      unawaited(_choosePlace('Search for your $label address', set));

  void _setTab(_Tab tab) {
    _request++;
    setState(() {
      _tab = tab;
      _selected = null;
    });
    _setSheet(_middle);
  }

  void _back() {
    if (_selected != null) {
      _closePlace();
    } else if (_tab != _Tab.explore) {
      _setTab(_Tab.explore);
    } else {
      _closeCategory();
    }
  }

  // Layout ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final library = widget.library;
    return PopScope(
      canPop: _selected == null && _category == null && _tab == _Tab.explore,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        bottomNavigationBar: _tabs(),
        body: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: widget.showMap
                    ? MapView(
                        key: _map,
                        style: buildMapStyle(
                          night: night,
                          buildings3d: library.buildings3d,
                          showPlaces: library.showPlaces,
                        ),
                        showPlaces: library.showPlaces,
                        showLocation: _showLocation,
                        results: _results,
                        resultColor: _category?.color ?? accentBlue,
                        selected: _selected,
                        onPlaceTap: _openPlace,
                        onEmptyTap: _closePlace,
                        onLongPress: _dropPin,
                        onLocation: (latitude, longitude) =>
                            _me = (latitude: latitude, longitude: longitude),
                      )
                    : const SizedBox(),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 12,
                right: 14,
                child: Column(
                  children: [
                    MapButton(
                      icon: Icons.layers_outlined,
                      tooltip: 'Map layers',
                      onPressed: _showLayers,
                    ),
                    const SizedBox(height: 10),
                    MapButton(
                      icon: Icons.traffic,
                      tooltip: 'Live traffic in Google Maps',
                      onPressed: () => openLink(
                        context,
                        GoogleMapsLink.traffic(
                          _centre.latitude,
                          _centre.longitude,
                          _map.currentState?.zoom ?? 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _aboveSheet(box.maxHeight),
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (n) {
                  _sheetSize.value = n.extent;
                  return false;
                },
                child: DraggableScrollableSheet(
                  controller: _sheet,
                  initialChildSize: _middle,
                  minChildSize: _low,
                  maxChildSize: _high,
                  snap: true,
                  snapSizes: const [_middle],
                  builder: _panel,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The location and 3D buttons and the data credit, which ride on top of
  /// the panel until it covers most of the map.
  Widget _aboveSheet(double height) => ValueListenableBuilder(
    valueListenable: _sheetSize,
    builder: (context, size, child) => Positioned(
      left: 14,
      right: 14,
      bottom: min(size, 0.6) * height + 12,
      child: child!,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: GestureDetector(
              onTap: () => openLink(
                context,
                Uri.parse('https://www.openstreetmap.org/copyright'),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface
                      .withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '© OpenStreetMap, OpenMapTiles',
                  style: TextStyle(fontSize: 10),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          children: [
            MapButton(
              text: _tilted ? '2D' : '3D',
              tooltip: _tilted ? 'Switch to 2D' : 'Switch to 3D',
              onPressed: () {
                setState(() => _tilted = !_tilted);
                _map.currentState?.setTilted(_tilted);
              },
            ),
            const SizedBox(height: 10),
            MapButton(
              icon: _showLocation
                  ? Icons.my_location
                  : Icons.location_searching,
              tooltip: 'My location',
              active: _showLocation,
              onPressed: _goToMe,
            ),
          ],
        ),
      ],
    ),
  );

  Widget _panel(BuildContext context, ScrollController scroll) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      elevation: 10,
      shadowColor: Colors.black54,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: widget.library,
            builder: (context, _) => _panelContent(),
          ),
        ],
      ),
    );
  }

  Widget _panelContent() {
    if (_selected case final place?) {
      final me = _me;
      return PlaceDetails(
        place: place,
        library: widget.library,
        loading: _loadingDetails,
        onClose: _closePlace,
        distance: me == null
            ? null
            : place.distanceTo(me.latitude, me.longitude),
      );
    }
    return switch (_tab) {
      _Tab.me => MePage(
        library: widget.library,
        onPlace: _openPlace,
        onChoose: _chooseFor,
      ),
      _Tab.routes => RoutesPage(
        library: widget.library,
        onChoose: (set) => _choosePlace('Where do you want to go?', set),
      ),
      _Tab.explore => _category == null ? _explore() : _categoryResults(),
    };
  }

  Widget _explore() {
    final colors = Theme.of(context).colorScheme;
    final library = widget.library;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Material(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _search,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, color: colors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Where to?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        FrequentPlaces(
          home: library.home,
          work: library.work,
          onHome: () => library.home == null
              ? _chooseFor('Home', library.setHome)
              : _openPlace(library.home!),
          onWork: () => library.work == null
              ? _chooseFor('Work', library.setWork)
              : _openPlace(library.work!),
        ),
        CategoryGrid(onTap: _openCategory),
        if (library.recent.isNotEmpty) ...[
          const SectionTitle('Recent'),
          for (final place in library.recent.take(5))
            PlaceTile(
              place: place,
              icon: Icons.history,
              onTap: () => _openPlace(place),
            ),
        ],
      ],
    );
  }

  Widget _categoryResults() {
    final category = _category!;
    final from = _me ?? _centre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          category.label,
          trailing: Row(
            children: [
              if (!_loadingResults)
                TextButton(
                  onPressed: () => _openCategory(category),
                  child: const Text('Search this area'),
                ),
              IconButton(
                tooltip: 'Close',
                onPressed: _closeCategory,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        if (_loadingResults)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_resultsError case final error?)
          MessageView(
            icon: Icons.cloud_off,
            text: error,
            action: 'Try again',
            onAction: () => _openCategory(category),
          )
        else if (_results.isEmpty)
          const MessageView(
            icon: Icons.search_off,
            text: 'Nothing mapped within 5 km. Move the map and search again.',
          ),
        for (final place in _results)
          PlaceTile(
            place: place,
            icon: category.icon,
            distance: place.distanceTo(from.latitude, from.longitude),
            onTap: () => _openPlace(place),
          ),
      ],
    );
  }

  Widget _tabs() {
    final colors = Theme.of(context).colorScheme;
    return NavigationBar(
      height: 64,
      backgroundColor: colors.surface,
      indicatorColor: colors.primary.withValues(alpha: 0.14),
      selectedIndex: _tab.index,
      onDestinationSelected: (i) => _setTab(_Tab.values[i]),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore),
          label: 'Explore',
        ),
        NavigationDestination(
          icon: Icon(Icons.directions_outlined),
          selectedIcon: Icon(Icons.directions),
          label: 'Routes',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Me',
        ),
      ],
    );
  }

  void _showLayers() {
    final library = widget.library;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListenableBuilder(
          listenable: library,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionTitle('Map layers'),
              SwitchListTile(
                secondary: const Icon(Icons.apartment),
                title: const Text('3D buildings'),
                value: library.buildings3d,
                onChanged: (on) => library.buildings3d = on,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.storefront),
                title: const Text('Places on the map'),
                value: library.showPlaces,
                onChanged: (on) => library.showPlaces = on,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.dark_mode_outlined),
                title: const Text('Night map'),
                value: Theme.of(context).brightness == Brightness.dark,
                onChanged: (on) =>
                    library.themeMode = on ? ThemeMode.dark : ThemeMode.light,
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
