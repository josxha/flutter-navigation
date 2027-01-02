import 'package:material_ui/material_ui.dart';

/// Shows an error until the user closes it.
class const MessageCard({
  required final String message,
  required final VoidCallback onClose,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Card(
    margin: .zero,
    child: Row(
      crossAxisAlignment: .start,
      children: [
        Expanded(child: MessageText(message)),
        IconButton(
          onPressed: onClose,
          icon: const Icon(Icons.close),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        ),
      ],
    ),
  );
}

/// The text of an error, which screen readers say at once.
class const MessageText(final String message, {super.key})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const .symmetric(horizontal: 16, vertical: 12),
      child: Text(
        message,
        maxLines: 4,
        overflow: .ellipsis,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}
