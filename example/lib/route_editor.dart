import 'package:flutter/foundation.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';

/// Changes the stops of a trip, with a new route after each change.
class RouteEditor(final NavigationController _controller)
    extends ChangeNotifier {
  /// The stops of the change on its way.
  List<RoutePoint>? _draft;

  /// Counts the changes, as a new one replaces the one before.
  int _changes = 0;
  bool _isDisposed = false;

  /// Why the last change failed, or null.
  RouteEditorError? error;

  /// Whether a change waits for its route.
  bool get isLoading => _draft != null;

  /// The stops ahead, with the destination at the end.
  List<RoutePoint> get stops =>
      _draft ?? _controller.state?.remainingWaypoints ?? const [];

  /// Drives over [position] next.
  Future<void> add(GeoPoint position) =>
      _change([RoutePoint(position: position), ...stops]);

  /// Leaves out the stop at [index]. Without the last one, the stop before is
  /// the destination.
  Future<void> removeAt(int index) => _change([...stops]..removeAt(index));

  /// Moves the stop at [from] to the place [to].
  Future<void> move(int from, int to) async {
    if (from == to) return;
    final moved = [...stops];
    moved.insert(to, moved.removeAt(from));
    await _change(moved);
  }

  Future<void> _change(List<RoutePoint> stops) async {
    final state = _controller.state;
    if (state == null || state.status == .arrived || stops.isEmpty) return;
    final change = ++_changes;
    _draft = stops;
    error = null;
    notifyListeners();
    RouteEditorError? failure;
    try {
      if (await _controller.changeWaypoints(stops) == .noRoute) {
        failure = const RouteEditorError(null);
      }
    } on Exception catch (exception) {
      failure = RouteEditorError(exception);
    }
    if (_isDisposed || change != _changes) return;
    _draft = null;
    error = failure;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

/// A change of the route failed.
class const RouteEditorError(
  /// What went wrong, or null if there is no such route.
  final Exception? cause,
);
