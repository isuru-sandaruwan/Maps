import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maps/vehicle_icon.dart';

void main() {
  test('every vehicle has a picture for each side and colour', () {
    final needed = {
      for (final icon in VehicleIcon.values.where((i) => i.isPicture))
        for (final side in VehicleSide.values)
          for (final color in VehicleColor.values) icon.picture(side, color),
    };
    final files = Directory('assets/vehicles').listSync().map((f) => f.path);
    expect(files.toSet(), needed);
  });
}
