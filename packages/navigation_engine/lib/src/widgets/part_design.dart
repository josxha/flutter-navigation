import 'package:flutter/widgets.dart';

/// How a part of the screen looks, which gets [T] to show.
///
/// ```dart
/// NavigationDesign(
///   tripProgress: .custom(
///     builder: (context, data) => MyProgress(state: data.state),
///   ),
/// )
/// ```
///
/// {@category Widgets}
sealed class const PartDesign<T>._() {
  /// The widget of this package, with the style and the labels.
  const factory standard() = StandardDesign<T>;

  /// A widget of your own.
  const factory custom({
    required Widget Function(BuildContext context, T data) builder,
    double? height,
  }) = CustomDesign<T>;
}

/// See [PartDesign.standard].
///
/// {@category Widgets}
final class const StandardDesign<T>() extends PartDesign<T> {
  this : super._();
}

/// See [PartDesign.custom].
///
/// {@category Widgets}
final class const CustomDesign<T>({
  /// Builds the widget. It is called again when the data changes.
  required final Widget Function(BuildContext context, T data) builder,

  /// The height of the widget if it covers the top or the bottom of the map, to
  /// keep the user and the route in the rest. Null for about the height of the
  /// standard widget.
  final double? height,
}) extends PartDesign<T> {
  this : super._();
}
