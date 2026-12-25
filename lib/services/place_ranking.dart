import '../models/place.dart';

/// [found] in the order a person expects while typing [query], without
/// repeats. The search server puts nearby places so far ahead that a shop next
/// door can hide the town of the same name.
///
/// How well the name fits comes first, then the distance from the given point,
/// where a town counts as nearer than a shop. [found] must be in the server's
/// order.
List<Place> rankPlaces(
  List<Place> found,
  String query,
  double lat,
  double lon,
) {
  final asked = _words(query);
  final seen = <String>{};
  final ranked = [
    for (final (index, place) in found.indexed)
      if (seen.add(
        '${place.name}|${place.kind}|${place.address}'.toLowerCase(),
      ))
        (
          place: place,
          index: index,
          fit: _fit(asked, place),
          far:
              (place.distanceTo(lat, lon) / 1000 + 1) /
              (_importance[place.kind] ?? 1),
        ),
  ];
  ranked.sort((a, b) {
    if (a.fit != b.fit) return a.fit.compareTo(b.fit);
    // The server also knows other spellings and names in Sinhala and Tamil.
    // Where the text looks different, only the server knows how well it fits.
    final by = a.fit == _unknown ? 0 : a.far.compareTo(b.far);
    return by != 0 ? by : a.index.compareTo(b.index);
  });
  return [for (final entry in ranked) entry.place];
}

const _unknown = 4;

/// How many times farther away a place may be and still count as equally near.
const _importance = {
  'City': 50,
  'Airport': 20,
  'Town': 15,
  'Area': 10,
  'Suburb': 3,
  'Station': 3,
  'Village': 2,
};

/// 0 when the name is what was typed, up to [_unknown] when the typed words
/// are not in the name or the address.
int _fit(List<String> asked, Place place) {
  final name = _words(place.name);
  final whole = name.join(' '), typed = asked.join(' ');
  if (whole == typed) return 0;
  if (whole.startsWith(typed)) return 1;
  bool allIn(List<String> words) =>
      asked.every((a) => words.any((word) => word.startsWith(a)));
  if (allIn(name)) return 2;
  if (allIn([...name, ..._words(place.address)])) return 3;
  return _unknown;
}

List<String> _words(String text) => text
    .toLowerCase()
    .replaceAll(RegExp("['’.]"), '')
    .split(RegExp(r'[\s,/()\-]+'))
    .where((word) => word.isNotEmpty)
    .toList();
