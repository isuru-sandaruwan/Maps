import 'dart:math' as math;

/// A point of interest, an address, or a dropped pin.
class Place {
  const Place({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.address = '',
    this.kind = '',
    this.osmType,
    this.osmId,
    this.phone,
    this.website,
    this.openingHours,
  });

  final String name;
  final double latitude;
  final double longitude;
  final String address;

  /// What the place is, in words, such as "Fuel station".
  final String kind;

  /// "N", "W" or "R" for an OpenStreetMap node, way or relation.
  final String? osmType;
  final int? osmId;
  final String? phone;
  final String? website;
  final String? openingHours;

  /// Identifies the place in saved lists.
  String get id => osmId != null && osmType != null
      ? '$osmType$osmId'
      : '${latitude.toStringAsFixed(5)},${longitude.toStringAsFixed(5)}';

  /// Reads one feature of a Photon search answer. Returns null without a point.
  static Place? fromPhoton(Map<String, dynamic> feature) {
    final coordinates = (feature['geometry'] as Map?)?['coordinates'];
    if (coordinates is! List || coordinates.length < 2) return null;
    final p = (feature['properties'] as Map?)?.cast<String, dynamic>() ?? {};
    String? text(String key) {
      final value = p[key]?.toString().trim();
      return value == null || value.isEmpty ? null : value;
    }

    final street = [text('housenumber'), text('street')].nonNulls.join(' ');
    final name = text('name') ?? (street.isEmpty ? null : street);
    final parts = <String>{
      if (street.isNotEmpty) street,
      ?text('locality'),
      ?text('district'),
      ?text('city'),
      // Many villages share a name, so the district (Photon's county) matters.
      ?text('county') ?? text('state'),
      if (text('countrycode') != 'LK') ?text('country'),
    }..remove(name);
    return Place(
      name: name ?? (parts.isEmpty ? 'Dropped pin' : parts.first),
      longitude: (coordinates[0] as num).toDouble(),
      latitude: (coordinates[1] as num).toDouble(),
      address: parts.join(', '),
      kind: describeKind(text('osm_key'), text('osm_value')),
      osmType: text('osm_type'),
      osmId: (p['osm_id'] as num?)?.toInt(),
    );
  }

  /// Reads one element of an Overpass answer. Returns null without a point or
  /// a name, because an unnamed result is no use in a list.
  static Place? fromOverpass(Map<String, dynamic> element) {
    final centre = (element['center'] as Map?) ?? element;
    final lat = centre['lat'], lon = centre['lon'];
    final tags = (element['tags'] as Map?)?.cast<String, dynamic>() ?? {};
    final name = (tags['name:en'] ?? tags['name'] ?? tags['brand']) as String?;
    if (lat is! num || lon is! num || name == null) return null;
    final key = _kindKeys.where(tags.containsKey).firstOrNull;
    final street = [
      tags['addr:housenumber'],
      tags['addr:street'],
    ].nonNulls.join(' ');
    return Place(
      name: name,
      latitude: lat.toDouble(),
      longitude: lon.toDouble(),
      address: [
        if (street.isNotEmpty) street,
        ?tags['addr:city'] as String?,
      ].join(', '),
      kind: describeKind(key, tags[key] as String?),
      osmType: switch (element['type']) {
        'node' => 'N',
        'way' => 'W',
        'relation' => 'R',
        _ => null,
      },
      osmId: (element['id'] as num?)?.toInt(),
      phone: (tags['phone'] ?? tags['contact:phone']) as String?,
      website: (tags['website'] ?? tags['contact:website']) as String?,
      openingHours: tags['opening_hours'] as String?,
    );
  }

  static const _kindKeys = [
    'amenity', 'shop', 'tourism', 'leisure', 'healthcare', 'railway', //
    'highway', 'historic', 'office', 'place',
  ];

  static String describeKind(String? key, String? value) {
    if (value == null) return '';
    const special = {
      'fuel': 'Fuel station',
      'atm': 'ATM',
      'place_of_worship': 'Place of worship',
      'bus_stop': 'Bus stop',
      'administrative': 'Area',
      'aerodrome': 'Airport',
    };
    if (special[value] case final name?) return name;
    if (key == 'highway') return 'Road';
    final generic = value == 'yes' ? (key ?? '') : value;
    if (generic.isEmpty) return '';
    final words = generic.replaceAll('_', ' ');
    final label = words[0].toUpperCase() + words.substring(1);
    return key == 'shop' && value != 'yes' && !words.contains('shop')
        ? '$label shop'
        : label;
  }

  /// This place with any missing details filled in from [other].
  Place withDetailsFrom(Place other) => Place(
    name: name,
    latitude: latitude,
    longitude: longitude,
    address: address.isNotEmpty ? address : other.address,
    kind: kind.isNotEmpty ? kind : other.kind,
    osmType: osmType ?? other.osmType,
    osmId: osmId ?? other.osmId,
    phone: phone ?? other.phone,
    website: website ?? other.website,
    openingHours: openingHours ?? other.openingHours,
  );

  /// Distance in metres along the earth's surface.
  double distanceTo(double lat, double lon) {
    const radius = 6371000.0, rad = math.pi / 180;
    final dLat = (lat - latitude) * rad, dLon = (lon - longitude) * rad;
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(latitude * rad) *
            math.cos(lat * rad) *
            math.pow(math.sin(dLon / 2), 2);
    return 2 * radius * math.asin(math.min(1, math.sqrt(a)));
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'address': address,
    'kind': kind,
    'osmType': ?osmType,
    'osmId': ?osmId,
    'phone': ?phone,
    'website': ?website,
    'openingHours': ?openingHours,
  };

  factory Place.fromJson(Map<String, dynamic> json) => Place(
    name: json['name'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    address: json['address'] as String? ?? '',
    kind: json['kind'] as String? ?? '',
    osmType: json['osmType'] as String?,
    osmId: json['osmId'] as int?,
    phone: json['phone'] as String?,
    website: json['website'] as String?,
    openingHours: json['openingHours'] as String?,
  );
}

String formatDistance(double metres) {
  if (metres < 1000) return '${(metres / 10).round() * 10} m';
  final km = metres / 1000;
  return '${km < 10 ? km.toStringAsFixed(1) : km.round()} km';
}
