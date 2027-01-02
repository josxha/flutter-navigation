import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:navigation_example/app_texts.dart';

/// Changes the stops of a trip, with a new route after each change.
class RouteEditor(final NavigationController _controller)
    extends ChangeNotifier {
  /// The stops of the change on its way, or of one that failed.
  List<RoutePoint>? _draft;

  /// The places that were ahead at the time of the [_draft].
  Set<GeoPoint> _aheadBefore = const {};

  /// Waits for more changes, as the servers take one request per second.
  Timer? _request;

  /// Counts the changes, as a new one replaces the one before.
  int _changes = 0;
  bool _isDisposed = false;

  /// Why the last change failed, or null. The [stops] stay as the user wants
  /// them, to change what is wrong.
  RouteEditorError? error;

  /// Whether a change waits for its route.
  bool get isLoading => _draft != null && error == null;

  /// The stops ahead, with the destination at the end.
  List<RoutePoint> get stops {
    final ahead = _controller.state?.remainingWaypoints ?? const [];
    final draft = _draft;
    if (draft == null) return ahead;
    // The user can reach a stop before the change is done.
    final reached = _aheadBefore.difference(_placesOf(ahead));
    return [
      for (final stop in draft)
        if (!reached.contains(stop.position)) stop,
    ];
  }

  static Set<GeoPoint> _placesOf(List<RoutePoint> stops) => {
    for (final stop in stops) stop.position,
  };

  /// Drives over [position] next.
  void add(GeoPoint position) =>
      _change([RoutePoint(position: position), ...stops]);

  /// Leaves out the stop at [index]. Without the last one, the stop before is
  /// the destination.
  void removeAt(int index) => _change([...stops]..removeAt(index));

  /// Moves the stop at [from] to the place [to].
  void move(int from, int to) {
    if (from == to) return;
    final moved = [...stops];
    moved.insert(to, moved.removeAt(from));
    _change(moved);
  }

  /// Goes back to the stops of the trip if the last change failed.
  void discardFailed() {
    if (error == null) return;
    _draft = null;
    error = null;
    notifyListeners();
  }

  void _change(List<RoutePoint> stops) {
    final state = _controller.state;
    if (state == null || state.status == .arrived || stops.isEmpty) return;
    _changes++;
    _draft = stops;
    _aheadBefore = _placesOf(state.remainingWaypoints);
    error = null;
    notifyListeners();
    _request?.cancel();
    _request = Timer(
      const Duration(seconds: 1),
      () => unawaited(_requestRoute()),
    );
  }

  Future<void> _requestRoute() async {
    final change = _changes;
    final stops = this.stops;
    final state = _controller.state;
    if (state == null || state.status == .arrived || stops.isEmpty) {
      _draft = null;
      return notifyListeners();
    }
    RouteEditorError? failure;
    try {
      if (await _controller.changeWaypoints(stops) == .noRoute) {
        failure = const RouteEditorError(null);
      }
    } on Exception catch (exception) {
      failure = RouteEditorError(exception);
    }
    if (_isDisposed || change != _changes) return;
    if (failure == null) _draft = null;
    error = failure;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _request?.cancel();
    super.dispose();
  }
}

/// A change of the route failed.
class const RouteEditorError(
  /// What went wrong, or null if there is no such route.
  final Exception? cause,
) {
  /// What to tell the user.
  String describe(AppTexts texts) =>
      cause == null ? texts.noRouteBetween : '${texts.routeFailed} $cause';
}
