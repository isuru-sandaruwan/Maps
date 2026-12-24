import 'package:material_ui/material_ui.dart';

import '../models/trip_route.dart';
import 'theme.dart';

/// Colours for traffic on a route, shared with the bar beside the map.
Color trafficColor(Traffic traffic) => switch (traffic) {
  Traffic.unknown => const Color(0xFF2F7BFF),
  Traffic.low => const Color(0xFF20B465),
  Traffic.moderate => const Color(0xFFF7A823),
  Traffic.heavy => const Color(0xFFEA4335),
  Traffic.severe => const Color(0xFF961C1C),
};

/// The whole trip as an upright bar: the start at the bottom, the destination
/// at the top, the traffic in between, and an arrow that climbs on the way.
class TripProgressBar extends StatelessWidget {
  const TripProgressBar({
    super.key,
    required this.route,
    required this.travelled,
  });

  static const width = 24.0;

  final TripRoute route;

  /// Metres along [route].
  final double travelled;

  @override
  Widget build(BuildContext context) {
    final share = route.length <= 0
        ? 0.0
        : (travelled / route.length).clamp(0.0, 1.0);
    return Semantics(
      label: 'Trip progress',
      value: '${(share * 100).round()} percent',
      child: CustomPaint(
        size: const Size(width, double.infinity),
        painter: _BarPainter(route, share),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.route, this.share);

  final TripRoute route;
  final double share;

  static const _arrow = 11.0; // Half the height of the arrow's circle.

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final top = _arrow, bottom = size.height - _arrow;
    double y(double part) => bottom - (bottom - top) * part;
    final bar = RRect.fromLTRBR(
      middle - 4,
      top,
      middle + 4,
      bottom,
      const Radius.circular(4),
    );
    canvas
      ..drawRRect(bar.inflate(2), Paint()..color = Colors.white)
      ..save()
      ..clipRRect(bar);
    void fill(double from, double to, Color color) => canvas.drawRect(
      Rect.fromLTRB(bar.left, y(to), bar.right, y(from)),
      Paint()
        ..color = color
        ..isAntiAlias = false, // No thin gaps between the pieces.
    );
    fill(0, 1, trafficColor(Traffic.unknown));
    final traffic = route.traffic;
    for (var i = 0; i < traffic.length;) {
      var end = i + 1;
      while (end < traffic.length && traffic[end] == traffic[i]) {
        end++;
      }
      fill(
        route.along[i] / route.length,
        route.along[end] / route.length,
        trafficColor(traffic[i]),
      );
      i = end;
    }
    fill(0, share, const Color(0xFFA9B0BB)); // Already travelled.
    canvas.restore();

    final at = Offset(middle, y(share));
    canvas
      ..drawCircle(at, _arrow, Paint()..color = Colors.white)
      ..drawPath(
        Path()
          ..moveTo(at.dx, at.dy - 8)
          ..lineTo(at.dx + 6.5, at.dy + 6)
          ..lineTo(at.dx, at.dy + 3)
          ..lineTo(at.dx - 6.5, at.dy + 6)
          ..close(),
        Paint()..color = accentBlue,
      );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.share != share || !identical(old.route, route);
}
