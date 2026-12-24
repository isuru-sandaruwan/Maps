import 'package:material_ui/material_ui.dart';

/// A kind of place people look for nearby.
class PlaceCategory {
  const PlaceCategory(this.label, this.icon, this.color, this.filters);

  final String label;
  final IconData icon;
  final Color color;

  /// OpenStreetMap tag filters; a place matching any of them is a result.
  final List<String> filters;

  static const all = [
    PlaceCategory('Food', Icons.restaurant, Color(0xFFFF7A33), [
      '["amenity"~"^(restaurant|fast_food|food_court)\$"]',
    ]),
    PlaceCategory('Fuel', Icons.local_gas_station, Color(0xFF2F7BFF), [
      '["amenity"="fuel"]',
    ]),
    PlaceCategory('Hotels', Icons.hotel, Color(0xFF8A5CF6), [
      '["tourism"~"^(hotel|guest_house|hostel)\$"]',
    ]),
    PlaceCategory('Cafes', Icons.local_cafe, Color(0xFFB7793F), [
      '["amenity"="cafe"]',
    ]),
    PlaceCategory('Groceries', Icons.shopping_cart, Color(0xFF14B87A), [
      '["shop"~"^(supermarket|convenience)\$"]',
    ]),
    PlaceCategory('ATMs', Icons.atm, Color(0xFF0FA5B8), [
      '["amenity"~"^(atm|bank)\$"]',
    ]),
    PlaceCategory('Pharmacies', Icons.local_pharmacy, Color(0xFFF0476B), [
      '["amenity"="pharmacy"]',
    ]),
    PlaceCategory('Hospitals', Icons.local_hospital, Color(0xFFE5383B), [
      '["amenity"~"^(hospital|clinic)\$"]',
    ]),
    PlaceCategory('Parking', Icons.local_parking, Color(0xFF3D6BE0), [
      '["amenity"="parking"]',
    ]),
    PlaceCategory('Sights', Icons.photo_camera, Color(0xFFE59A0C), [
      '["tourism"~"^(attraction|museum|viewpoint)\$"]',
    ]),
  ];
}
