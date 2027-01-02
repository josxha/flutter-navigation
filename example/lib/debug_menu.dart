import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';

/// A button with what can go wrong on a trip, to test it.
class const DebugMenu({
  /// Lets the simulated driver miss the next turn, or null without one.
  required final VoidCallback? onMissTurn,

  /// Lets the simulated driver leave the route now, or null if that is not
  /// possible.
  required final VoidCallback? onLeaveRoute,

  /// Whether the locations don't arrive.
  required final bool isGpsOff,
  required final ValueChanged<bool> onGpsOffChanged,

  /// Whether a simulation drives instead of the user.
  required final bool isSimulation,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return MenuAnchor(
      menuChildren: [
        if (isSimulation) ...[
          MenuItemButton(
            leadingIcon: const Icon(Icons.turn_slight_right),
            onPressed: onMissTurn,
            child: Text(texts.missTurn),
          ),
          MenuItemButton(
            leadingIcon: const Icon(Icons.wrong_location_outlined),
            onPressed: onLeaveRoute,
            child: Text(texts.leaveRoute),
          ),
        ],
        CheckboxMenuButton(
          value: isGpsOff,
          onChanged: (isOff) => onGpsOffChanged(isOff ?? false),
          child: Text(texts.gpsOff),
        ),
      ],
      builder: (context, menu, _) => FloatingActionButton.small(
        heroTag: null,
        tooltip: texts.debug,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        child: const Icon(Icons.bug_report_outlined),
      ),
    );
  }
}
