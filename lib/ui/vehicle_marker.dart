import 'package:material_ui/material_ui.dart';

import '../vehicle_icon.dart';
import 'map_view.dart';

/// What stands for the person, for the middle of a map that follows them.
class VehicleMarker extends StatelessWidget {
  const VehicleMarker({
    super.key,
    required this.icon,
    required this.color,
    required this.fromBehind,
  });

  final VehicleIcon icon;
  final VehicleColor color;

  /// Seen from behind, on a tilted map, or from above, on a flat one.
  final bool fromBehind;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: SizedBox.square(
        key: ValueKey((icon, color, fromBehind)),
        dimension: icon.size,
        child: icon.isPicture
            ? FractionalTranslation(
                translation: Offset(0, fromBehind ? -VehicleIcon.lift : 0),
                child: Image.asset(
                  icon.picture(
                    fromBehind ? VehicleSide.behind : VehicleSide.above,
                    color,
                  ),
                ),
              )
            : const CustomPaint(painter: _ArrowPainter()),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  @override
  void paint(Canvas canvas, Size size) => paintVehicle(canvas, size);

  @override
  bool shouldRepaint(_ArrowPainter oldDelegate) => false;
}

/// The name of the road, under the vehicle.
class RoadPill extends StatelessWidget {
  const RoadPill(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 210),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.inverseSurface,
      borderRadius: BorderRadius.circular(20),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
    ),
    child: Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
