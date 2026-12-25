import 'package:material_ui/material_ui.dart';

import '../vehicle_icon.dart';
import 'map_view.dart';

/// What stands for the person, for the middle of a map that follows them.
class VehicleMarker extends StatelessWidget {
  const VehicleMarker({
    super.key,
    required this.icon,
    required this.fromBehind,
    this.scale = 1,
    this.onRoad = true,
  });

  final VehicleIcon icon;

  /// Seen from behind, on a tilted map, or from above, on a flat one.
  final bool fromBehind;
  final double scale;

  /// Stands with its wheels or feet on the middle of the widget. Otherwise the
  /// picture itself is in the middle.
  final bool onRoad;

  @override
  Widget build(BuildContext context) {
    final size = icon.size(fromBehind: fromBehind) * scale;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: SizedBox.square(
        key: ValueKey((icon, fromBehind)),
        dimension: size,
        child: icon.isPicture
            ? FractionalTranslation(
                translation: Offset(0, fromBehind && onRoad ? -icon.lift : 0),
                child: Image.asset(icon.picture(fromBehind: fromBehind)),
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

/// Lets the person choose what stands for them during a trip.
class VehiclePicker extends StatelessWidget {
  const VehiclePicker({super.key, required this.chosen, required this.onPick});

  final VehicleIcon chosen;
  final ValueChanged<VehicleIcon> onPick;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Row(
        children: [
          for (final icon in VehicleIcon.values)
            Expanded(
              child: Semantics(
                selected: icon == chosen,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onPick(icon),
                  child: Container(
                    margin: const EdgeInsets.all(3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: icon == chosen
                            ? colors.primary
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          width: 64,
                          height: 72,
                          child: Center(
                            child: OverflowBox(
                              maxWidth: 100,
                              maxHeight: 100,
                              child: VehicleMarker(
                                icon: icon,
                                fromBehind: true,
                                onRoad: false,
                                scale: icon.isPicture ? 92 / icon.tilted : 0.75,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          child: Text(
                            icon.label,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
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
