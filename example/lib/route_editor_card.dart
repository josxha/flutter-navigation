import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/message_card.dart';
import 'package:navigation_example/route_editor.dart';

/// The stops ahead, to change their order and to remove some. A tap on the map
/// adds one.
class const RouteEditorCard({
  required final RouteEditor editor,
  required final NavigationController controller,
  required final VoidCallback onClose,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Card(
      margin: .zero,
      clipBehavior: .antiAlias,
      child: ListenableBuilder(
        listenable: Listenable.merge([editor, controller]),
        builder: (context, _) => Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          children: [
            ListTile(
              title: Text(texts.editRoute),
              subtitle: Text(texts.addStopHint),
              trailing: IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              ),
            ),
            // Always there, so that the list doesn't move.
            LinearProgressIndicator(
              value: editor.isLoading ? null : 0,
              backgroundColor: Colors.transparent,
            ),
            Flexible(child: _buildStops(texts)),
          ],
        ),
      ),
    );
  }

  Widget _buildStops(AppTexts texts) {
    final stops = editor.stops;
    return ReorderableListView.builder(
      shrinkWrap: true,
      // Scrolls with the stops, as there is little space in landscape.
      header: switch (editor.error) {
        null => null,
        RouteEditorError(cause: null) => MessageText(texts.noRouteBetween),
        RouteEditorError(:final cause) => MessageText(
          '${texts.routeFailed} $cause',
        ),
      },
      buildDefaultDragHandles: false,
      itemCount: stops.length,
      onReorderItem: editor.move,
      itemBuilder: (context, index) {
        final RoutePoint(:position) = stops[index];
        final isLast = index == stops.length - 1;
        return ListTile(
          key: ValueKey((position, index)),
          dense: true,
          leading: ReorderableDragStartListener(
            index: index,
            child: const MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Icon(Icons.drag_handle),
            ),
          ),
          title: Text(
            isLast ? texts.destination : '${texts.stop} ${index + 1}',
          ),
          subtitle: Text(
            '${position.lat.toStringAsFixed(5)}, '
            '${position.lon.toStringAsFixed(5)}',
          ),
          trailing: stops.length == 1
              ? null
              : IconButton(
                  onPressed: () => editor.removeAt(index),
                  icon: const Icon(Icons.delete_outline),
                  tooltip: texts.remove,
                ),
        );
      },
    );
  }
}
