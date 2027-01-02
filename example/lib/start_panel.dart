import 'dart:async';

import 'package:maplibre_navigation/maplibre_navigation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navigation_example/app_texts.dart';
import 'package:navigation_example/message_card.dart';
import 'package:navigation_example/trip_options.dart';
import 'package:url_launcher/url_launcher.dart';

/// The options of the start page, above a button that starts the navigation.
class const StartPanel({
  required final TripSettings settings,
  required final ValueChanged<TripSettings> onChanged,
  required final ValueChanged<AppLanguage> onLanguageChanged,

  /// Called to set a point to the location of the device.
  required final ValueChanged<TripPoint> onUseDeviceLocation,

  /// The route to start, or null if there is none or while it is loading.
  required final NavigationRoute? route,

  /// All ways to the destination, with the [route].
  required final List<NavigationRoute> routes,
  required final ValueChanged<NavigationRoute> onRouteSelected,

  /// The elevations of [route], or null if they are not known.
  required final ElevationProfile? elevations,
  required final bool isLoading,

  /// What went wrong, or null.
  required final String? message,
  required final VoidCallback onCloseMessage,
  required final VoidCallback onStart,

  /// Called to start without a route.
  required final VoidCallback onStartFreeDrive,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const .all(16),
              children: [
                _Section(title: texts.route, child: _buildRoute(texts)),
                if (route case final route?)
                  Padding(
                    padding: const .only(bottom: 20),
                    child: RouteList(
                      routes: routes,
                      selected: route,
                      onSelected: onRouteSelected,
                      style: _styleOf(context),
                      labels: settings.labels,
                    ),
                  ),
                if (elevations case final elevations?)
                  _Section(
                    title: texts.elevations,
                    child: ElevationChart(
                      profile: elevations,
                      style: _styleOf(context),
                      labels: settings.labels,
                    ),
                  ),
                _Section(
                  title: texts.travelBy,
                  child: _Choice(
                    values: TravelMode.values,
                    selected: settings.mode,
                    label: texts.mode,
                    onChanged: (mode) =>
                        onChanged(settings.copyWith(mode: mode)),
                  ),
                ),
                _Section(
                  title: texts.location,
                  child: _Choice(
                    values: LocationSource.values,
                    selected: settings.locationSource,
                    label: texts.source,
                    onChanged: (source) =>
                        onChanged(settings.copyWith(locationSource: source)),
                  ),
                ),
                if (settings.locationSource == .drive)
                  _Section(
                    title: texts.driveAnywhere,
                    child: Text(
                      texts.driveHint,
                    ),
                  ),
                if (settings.locationSource != .simulation)
                  Padding(
                    padding: const .only(bottom: 20),
                    child: OutlinedButton(
                      onPressed: onStartFreeDrive,
                      child: Text(texts.withoutRoute),
                    ),
                  ),
                if (settings.locationSource == .simulation)
                  _Section(
                    title: texts.simulationSpeed,
                    child: _Choice(
                      values: TripSettings.speeds,
                      selected: settings.speed,
                      label: (speed) => '$speed×',
                      onChanged: (speed) =>
                          onChanged(settings.copyWith(speed: speed)),
                    ),
                  ),
                _Section(
                  title: texts.traffic,
                  child: _Choice(
                    values: TrafficSource.values,
                    selected: settings.traffic,
                    label: texts.trafficSource,
                    onChanged: (traffic) =>
                        onChanged(settings.copyWith(traffic: traffic)),
                  ),
                ),
                _Section(
                  title: texts.map,
                  child: _Menu(
                    values: MapChoice.values,
                    selected: settings.map!,
                    label: texts.mapName,
                    onChanged: (map) => onChanged(settings.copyWith(map: map)),
                  ),
                ),
                _Section(
                  title: texts.routingService,
                  child: _buildService(context, texts),
                ),
                _Section(
                  title: texts.language,
                  child: Column(
                    crossAxisAlignment: .stretch,
                    spacing: 8,
                    children: [
                      _Menu(
                        values: AppLanguage.values,
                        selected: settings.language,
                        label: (language) => language.label,
                        onChanged: onLanguageChanged,
                      ),
                      if (!settings.service.hasVoice)
                        Text(
                          '${settings.service.label} ${texts.noVoice}',
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (message case final message?)
            MessageCard(message: message, onClose: onCloseMessage),
          const Divider(height: 1),
          Padding(padding: const .all(16), child: _buildStart(context)),
        ],
      ),
    );
  }

  static NavigationStyle _styleOf(BuildContext context) =>
      Theme.of(context).brightness == .dark
      ? NavigationStyle.dark
      : const NavigationStyle();

  Widget _buildRoute(AppTexts texts) => Column(
    crossAxisAlignment: .stretch,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final example in [...ExampleRoute.values, null])
            ChoiceChip(
              label: Text(example?.label ?? texts.myOwn),
              selected: example == settings.example,
              onSelected: (_) => onChanged(settings.withExample(example)),
            ),
        ],
      ),
      if (settings.example == null) _buildPoint(texts, .start),
      for (final (index, stop) in settings.stops.indexed)
        ListTile(
          contentPadding: const .only(left: 8),
          leading: const Icon(Icons.more_vert),
          title: Text('${texts.stop} ${index + 1}'),
          subtitle: Text(_format(stop)),
          trailing: IconButton(
            onPressed: () => onChanged(
              settings.withStops([...settings.stops]..removeAt(index)),
            ),
            icon: const Icon(Icons.delete_outline),
            tooltip: texts.remove,
          ),
        ),
      if (settings.example == null) _buildPoint(texts, .destination),
      Align(
        alignment: .centerLeft,
        child: TextButton.icon(
          onPressed: () => onChanged(
            settings.copyWith(
              isAddingStop: !settings.isAddingStop,
            ),
          ),
          icon: Icon(
            settings.isAddingStop
                ? Icons.close
                : Icons.add_location_alt_outlined,
          ),
          label: Text(
            settings.isAddingStop ? texts.addStopHint : texts.addStop,
          ),
        ),
      ),
      if (settings.example != null && !settings.isAddingStop)
        Text(texts.tapMap),
    ],
  );

  static String _format(GeoPoint point) =>
      '${point.lat.toStringAsFixed(5)}, ${point.lon.toStringAsFixed(5)}';

  Widget _buildPoint(AppTexts texts, TripPoint point) {
    final coordinate = point == .start ? settings.start : settings.destination;
    final isNext = !settings.isAddingStop && point == settings.nextPoint;
    return ListTile(
      contentPadding: const .only(left: 8),
      leading: Icon(point == .start ? Icons.trip_origin : Icons.place),
      title: Text(texts.point(point)),
      subtitle: Text(
        switch (coordinate) {
          _ when isNext => texts.tapHere,
          final coordinate? => _format(coordinate),
          null => texts.notChosen,
        },
      ),
      selected: isNext,
      onTap: () =>
          onChanged(settings.copyWith(nextPoint: point, isAddingStop: false)),
      trailing: IconButton(
        onPressed: () => onUseDeviceLocation(point),
        icon: const Icon(Icons.my_location),
        tooltip: texts.useMyLocation,
      ),
    );
  }

  Widget _buildService(BuildContext context, AppTexts texts) => Column(
    crossAxisAlignment: .stretch,
    spacing: 8,
    children: [
      _Choice(
        values: RoutingServer.values,
        selected: settings.service,
        label: (service) => service.label,
        onChanged: (service) => onChanged(settings.copyWith(service: service)),
      ),
      Text(
        texts.serviceNotice,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      Wrap(
        children: [
          _Link(
            texts.terms,
            'https://www.fossgis.de/arbeitsgruppen/osm-server/nutzungsbedingungen/',
          ),
          const _Link(
            '© OpenStreetMap',
            'https://www.openstreetmap.org/copyright',
          ),
          _Link(texts.fixTheMap, 'https://www.openstreetmap.org/fixthemap'),
        ],
      ),
    ],
  );

  Widget _buildStart(BuildContext context) {
    final route = this.route;
    final texts = AppTexts.of(context);
    final labels = settings.labels;
    return Row(
      spacing: 16,
      children: [
        Expanded(
          child: Text(
            switch (route) {
              _ when isLoading => texts.loadingRoute,
              final route? =>
                '${labels.duration(.new(seconds: route.duration.round()))} · '
                    '${labels.distance(route.distance)}',
              null when settings.points == null => texts.choosePoints,
              null => texts.noRoute,
            },
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        FilledButton.icon(
          onPressed: route == null ? null : onStart,
          icon: const Icon(Icons.navigation),
          label: Text(texts.start),
        ),
      ],
    );
  }
}

class const _Section({
  required final String title,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const .only(bottom: 20),
    child: Column(
      crossAxisAlignment: .stretch,
      spacing: 8,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        child,
      ],
    ),
  );
}

/// A few values side by side.
class const _Choice<T extends Object>({
  required final List<T> values,
  required final T selected,
  required final String Function(T) label,
  required final ValueChanged<T> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    showSelectedIcon: false,
    segments: [
      for (final value in values)
        ButtonSegment(value: value, label: Text(label(value))),
    ],
    selected: {selected},
    onSelectionChanged: (selection) => onChanged(selection.single),
  );
}

/// Many values in a menu.
class const _Menu<T extends Object>({
  required final List<T> values,
  required final T selected,
  required final String Function(T) label,
  required final ValueChanged<T> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DropdownMenu<T>(
    expandedInsets: .zero,
    requestFocusOnTap: false,
    initialSelection: selected,
    dropdownMenuEntries: [
      for (final value in values)
        DropdownMenuEntry(value: value, label: label(value)),
    ],
    onSelected: (value) {
      if (value != null) onChanged(value);
    },
  );
}

class const _Link(final String text, final String url) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => TextButton(
    style: const ButtonStyle(visualDensity: .compact),
    onPressed: () => unawaited(launchUrl(.parse(url))),
    child: Text(text),
  );
}
