import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';

/// The time of day after [left], in the format of the device or the language.
String arrivalTime(
  BuildContext context,
  Duration left,
  NavigationLabels labels,
) => labels.time(
  .now().add(left),
  use24HourFormat: _uses24HourFormat(context, labels),
);

bool _uses24HourFormat(BuildContext context, NavigationLabels labels) {
  final isSet = MediaQuery.alwaysUse24HourFormatOf(context);
  if (isSet || kIsWeb) return isSet || labels.uses24HourFormat;
  return switch (defaultTargetPlatform) {
    .android || .iOS => false,
    _ => labels.uses24HourFormat,
  };
}
