import 'package:material_ui/material_ui.dart';

import '../vehicle_icon.dart';
import 'vehicle_marker.dart';

/// Lets the person choose what stands for them during a trip, and its colour.
class VehicleSheet extends StatefulWidget {
  const VehicleSheet({
    super.key,
    required this.icon,
    required this.color,
    required this.onDone,
  });

  final VehicleIcon icon;
  final VehicleColor color;
  final void Function(VehicleIcon icon, VehicleColor color) onDone;

  @override
  State<VehicleSheet> createState() => _VehicleSheetState();
}

class _VehicleSheetState extends State<VehicleSheet> {
  late VehicleIcon _icon = widget.icon;
  late VehicleColor _color = widget.color;
  late PageController _pages = _startAt(_icon);

  static PageController _startAt(VehicleIcon icon) => PageController(
    viewportFraction: 0.46,
    initialPage: icon.kind.icons.indexOf(icon),
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _showKind(VehicleKind kind) {
    final old = _pages;
    setState(() {
      _icon = kind.icons.first;
      _pages = _startAt(_icon);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final icons = _icon.kind.icons;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose vehicle icon',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedButton<VehicleKind>(
                showSelectedIcon: false,
                segments: [
                  for (final kind in VehicleKind.values)
                    ButtonSegment(value: kind, label: Text(kind.label)),
                ],
                selected: {_icon.kind},
                onSelectionChanged: (kinds) => _showKind(kinds.single),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 156,
              child: PageView.builder(
                key: ValueKey(_icon.kind),
                controller: _pages,
                itemCount: icons.length,
                onPageChanged: (i) => setState(() => _icon = icons[i]),
                itemBuilder: (context, i) => _VehicleTile(
                  icon: icons[i],
                  color: _color,
                  chosen: icons[i] == _icon,
                  onTap: () => _pages.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  ),
                ),
              ),
            ),
            Text(
              _icon.label,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            Text(
              'Colour',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            Text(
              _icon.isPicture ? _color.label : 'The arrow is always blue',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            IgnorePointer(
              ignoring: !_icon.isPicture,
              child: Opacity(
                opacity: _icon.isPicture ? 1 : 0.3,
                child: Column(
                  children: [
                    for (final row in [
                      VehicleColor.values.take(4),
                      VehicleColor.values.skip(4),
                    ])
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final color in row)
                            _ColorButton(
                              color: color,
                              chosen: color == _color,
                              onTap: () => setState(() => _color = color),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: () {
                  widget.onDone(_icon, _color);
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleTile extends StatelessWidget {
  const _VehicleTile({
    required this.icon,
    required this.color,
    required this.chosen,
    required this.onTap,
  });

  final VehicleIcon icon;
  final VehicleColor color;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: icon.label,
      button: true,
      selected: chosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedScale(
          scale: chosen ? 1 : 0.8,
          duration: const Duration(milliseconds: 200),
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedOpacity(
                opacity: chosen && icon.isPicture ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Align(
                  alignment: const Alignment(0, 0.76),
                  child: Container(
                    width: icon.kind == VehicleKind.car ? 176 : 128,
                    height: 52,
                    decoration: ShapeDecoration(
                      color: accent.withValues(alpha: 0.18),
                      shape: OvalBorder(
                        side: BorderSide(color: accent, width: 2),
                      ),
                    ),
                  ),
                ),
              ),
              if (icon.isPicture)
                Image.asset(
                  icon.picture(VehicleSide.front, color),
                  width: 176,
                  height: 136,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                )
              else
                VehicleMarker(icon: icon, color: color, fromBehind: true),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColorButton extends StatelessWidget {
  const _ColorButton({
    required this.color,
    required this.chosen,
    required this.onTap,
  });

  final VehicleColor color;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: color.label,
      child: Semantics(
        button: true,
        selected: chosen,
        child: InkResponse(
          onTap: onTap,
          radius: 32,
          child: Container(
            width: 52,
            height: 52,
            margin: const EdgeInsets.all(5),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: chosen ? colors.primary : Colors.transparent,
                width: 3,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(color.argb),
                shape: BoxShape.circle,
                border: Border.all(color: colors.outlineVariant),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
