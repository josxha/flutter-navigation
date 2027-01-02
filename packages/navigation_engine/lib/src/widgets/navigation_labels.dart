import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:navigation_engine/src/distance_units.dart';
import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route.dart';
import 'package:navigation_engine/src/route_alert.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/segment_annotation.dart';
import 'package:navigation_engine/src/widgets/translated_labels.dart';

/// The texts of the widgets in English. Use [NavigationLabels.forLocale] for
/// other languages.
///
/// Extend it, or one of the translations, to change texts or to add a language.
/// The instructions come from the routing service, which usually takes a
/// language.
///
/// {@category Languages and units}
@immutable
class const NavigationLabels({
  /// The units of [distance] and [speed].
  final DistanceUnits units = .metric,

  /// The unit of [speed]. Without it, the one of [units].
  final SpeedUnit? speedUnit,

  /// What separates the decimals of a number.
  final String decimalSeparator = '.',

  /// Whether the language usually writes times as `14:05` instead of `2:05 PM`.
  ///
  /// On Android and iOS, the widgets use the setting of the device instead,
  /// which is `MediaQueryData.alwaysUse24HourFormat`. The other platforms don't
  /// tell it.
  final bool uses24HourFormat = false,
}) {
  /// The texts in the language of [locale], with its format of numbers and the
  /// units that are usual in its country. In English if there is no
  /// translation.
  ///
  /// Pass `Localizations.localeOf(context)` for the language of the app.
  factory forLocale(
    Locale locale, {
    DistanceUnits? units,
    SpeedUnit? speedUnit,
  }) {
    final languageCode = locale.languageCode;
    final countryCode = locale.countryCode ?? '';
    final create = switch (languageCode) {
      'de' => GermanLabels.new,
      'es' => SpanishLabels.new,
      'fr' => FrenchLabels.new,
      'it' => ItalianLabels.new,
      'nl' => DutchLabels.new,
      'pl' => PolishLabels.new,
      // As in other apps, Portuguese without a country is the one of Brazil.
      'pt' when const {'', 'BR'}.contains(countryCode) => BrazilianLabels.new,
      'pt' => PortugueseLabels.new,
      _ => NavigationLabels.new,
    };
    return create(
      units:
          units ??
          switch (countryCode) {
            'US' || 'LR' => .imperial,
            'GB' => .imperialYards,
            _ => .metric,
          },
      speedUnit: speedUnit,
      decimalSeparator: switch ((languageCode, countryCode)) {
        ('de' || 'it', 'CH' || 'LI') => '.',
        ('es', final country) when _countriesWithPoint.contains(country) => '.',
        ('en', final country) when _countriesWithComma.contains(country) => ',',
        ('de' || 'es' || 'fr' || 'it' || 'nl' || 'pl' || 'pt', _) => ',',
        _ => '.',
      },
      uses24HourFormat: switch (languageCode) {
        'en' => !_englishCountriesWith12Hours.contains(countryCode),
        'es' => const {'', 'ES'}.contains(countryCode),
        'de' || 'fr' || 'it' || 'nl' || 'pl' || 'pt' => true,
        _ => false,
      },
    );
  }

  /// The languages that [NavigationLabels.forLocale] has.
  static const languageCodes = ['de', 'en', 'es', 'fr', 'it', 'nl', 'pl', 'pt'];

  /// The countries that write Spanish with a decimal point. `419` is Latin
  /// America.
  static const _countriesWithPoint = {
    '419',
    'CU',
    'DO',
    'GT',
    'HN',
    'MX',
    'NI',
    'PA',
    'PE',
    'PR',
    'SV',
    'US',
  };

  /// The countries where English has a decimal comma, as in the CLDR. Most are
  /// in Europe.
  static const _countriesWithComma = {
    ...{'AT', 'BE', 'CZ', 'DE', 'DK', 'EE', 'ES', 'FI', 'FR', 'GE', 'HU'},
    ...{'ID', 'IT', 'LT', 'LV', 'NL', 'NO', 'PL', 'PT', 'RO', 'SE', 'SI'},
    ...{'SK', 'UA', 'ZA'},
  };

  /// The countries where English has times with 12 hours, out of those in the
  /// CLDR with many speakers.
  static const _englishCountriesWith12Hours = {
    ...{'', 'AE', 'AU', 'CA', 'HK', 'IN', 'MY', 'NZ', 'PH', 'PK', 'SG', 'US'},
  };

  /// Shown in place of the instruction after the arrival.
  String get arrived => 'You have arrived';

  /// Shown in place of the instruction for the end of the route, if the routing
  /// service sends no text for it.
  String get destination => 'Your destination';

  /// Shown below the instruction for a roundabout, if the routing service sends
  /// no text there.
  String roundaboutExit(int number) => 'Exit $number';

  /// The text for a maneuver with [content], which the step [next] starts with.
  String instruction(InstructionContent? content, RouteStep? next) {
    final text = content?.text ?? next?.instruction ?? next?.roadName ?? '';
    final type = content?.maneuverType ?? next?.maneuverType;
    return text.isEmpty && type == .arrive ? destination : text;
  }

  /// What screen readers say for the arrow of a maneuver, or an empty text if
  /// the [instruction] is enough.
  String maneuver(ManeuverType? type, ManeuverModifier? modifier) =>
      switch (type) {
        .arrive || .depart => '',
        .roundabout || .rotary || .roundaboutTurn => roundabout,
        .fork || .merge || .onRamp || .offRamp => switch (modifier) {
          .slightLeft || .left || .sharpLeft => keepLeft,
          .slightRight || .right || .sharpRight => keepRight,
          _ => goStraight,
        },
        _ => modifier == null ? '' : turn(modifier),
      };

  /// What screen readers say for a roundabout.
  String get roundabout => 'Roundabout';

  /// What screen readers say where the road splits, and the route goes to the
  /// left.
  String get keepLeft => 'Keep left';

  /// What screen readers say where the road splits, and the route goes to the
  /// right.
  String get keepRight => 'Keep right';

  /// What screen readers say if the route goes straight on.
  String get goStraight => 'Go straight on';

  /// What screen readers say for a turn.
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Turn around',
    .sharpRight => 'Turn right sharply',
    .right => 'Turn right',
    .slightRight => 'Turn right slightly',
    .straight => goStraight,
    .slightLeft => 'Turn left slightly',
    .left => 'Turn left',
    .sharpLeft => 'Turn left sharply',
  };

  /// What screen readers say for [lanes], or an empty text if there are none to
  /// take.
  String lanes(List<Lane> lanes) {
    final active = [
      for (final (index, lane) in lanes.indexed)
        if (lane.isActive) index + 1,
    ];
    return active.isEmpty ? '' : lanesOf(active, lanes.length);
  }

  /// The numbers of the [active] lanes out of [count], for [lanes].
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Lane ${active.single} of $count'
      : 'Lanes ${active.join(', ')} of $count';

  /// What screen readers say for the maneuver with [content], which the step
  /// [next] starts with: the [maneuver] and the [instruction].
  String announcement(InstructionContent? content, RouteStep? next) => [
    maneuver(
      content?.maneuverType ?? next?.maneuverType,
      content?.maneuverModifier ?? next?.maneuverModifier,
    ),
    instruction(content, next),
  ].where((text) => text.isNotEmpty).join(', ');

  /// Shown while a new route is on its way.
  String get rerouting => 'Finding a new route';

  /// Shown while the user is off the route and no new one is on its way.
  String get offRoute => 'Return to the route';

  /// Shown while the user goes along the route in the wrong direction.
  String get wrongWay => 'Wrong direction';

  /// Shown while the locations are too inaccurate to use.
  String get weakGps => 'Weak GPS signal';

  /// Shown while no locations arrive.
  String get noGps => 'No GPS signal';

  /// Shown for something ahead on the route, next to its distance.
  String alert(RouteAlert alert) => switch (alert) {
    TrafficAlert(congestion: .severe) => trafficJam,
    TrafficAlert() => heavyTraffic,
    IncidentAlert(:final incident) => switch (incident.type) {
      _ when incident.isClosed => this.incident(.roadClosure),
      null ||
      .miscellaneous ||
      .otherNews => incident.description ?? this.incident(.miscellaneous),
      final type => this.incident(type),
    },
    TollBoothAlert() => tollBooth,
    BorderAlert(:final countryCode) => border(country(countryCode)),
    CustomAlert(:final text) => text,
  };

  /// The text of an [alert] where traffic hardly moves.
  String get trafficJam => 'Traffic jam';

  /// The text of an [alert] for a lot of traffic.
  String get heavyTraffic => 'Heavy traffic';

  /// The text of an [alert] for an incident of this [type].
  String incident(IncidentType type) => switch (type) {
    .accident => 'Accident',
    .congestion => heavyTraffic,
    .construction => 'Road works',
    .disabledVehicle => 'Broken-down vehicle',
    .laneRestriction => 'Lane closed',
    .plannedEvent => 'Event',
    .roadClosure => 'Road closed',
    .roadHazard => 'Hazard on the road',
    .weather => 'Bad weather',
    .massTransit || .miscellaneous || .otherNews => 'Disruption',
  };

  /// The text of an [alert] for toll booths.
  String get tollBooth => 'Toll booth';

  /// The text of an [alert] for the border of a [country].
  String border(String country) => 'Border ($country)';

  /// The name of the country with this [code], such as `CH`. By default, it is
  /// the code.
  String country(String code) => code;

  /// The note that a route has a section of this [type].
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Motorway',
    .toll => 'Tolls',
    .tunnel => 'Tunnel',
    .ferry => 'Ferry',
    .restricted => 'Restricted road',
  };

  /// Shown before the first location.
  String get waitingForLocation => 'Waiting for your location';

  /// The button that ends the navigation.
  String get end => 'End navigation';

  /// The button that starts the navigation.
  String get start => 'Start navigation';

  /// The button that turns the voice off.
  String get mute => 'Mute the voice';

  /// The button that turns the voice on.
  String get unmute => 'Unmute the voice';

  /// The button that shows the whole route.
  String get overview => 'Show the whole route';

  /// The button that follows the user again.
  String get recenter => 'Follow my location';

  /// The button that zooms in.
  String get zoomIn => 'Zoom in';

  /// The button that zooms out.
  String get zoomOut => 'Zoom out';

  /// The instruction, which shows the next steps.
  String get showSteps => 'Show the next steps';

  /// The instruction, which hides the next steps.
  String get hideSteps => 'Hide the next steps';

  /// What screen readers say for a speed limit.
  String get speedLimit => 'Speed limit';

  /// What screen readers say for the speed of the user.
  String get yourSpeed => 'Your speed';

  /// The symbol for the unit of [speed].
  String get speedSymbol => (speedUnit ?? units.speed).symbol;

  /// The number for a speed of [metersPerSecond].
  int speed(double metersPerSecond) =>
      (metersPerSecond / (speedUnit ?? units.speed).inMetersPerSecond).round();

  /// A distance of [meters].
  String distance(double meters) {
    // The small unit up to 950, such as 950 m.
    final count = meters / units.metersPerSmall;
    final step = count < 300 ? 10 : 50;
    final rounded = (count / step).round() * step;
    if (rounded < 1000) return '$rounded ${units.smallSymbol}';
    final largeCount = meters / units.metersPerLarge;
    final number = largeCount
        .toStringAsFixed(largeCount < 9.95 ? 1 : 0)
        .replaceFirst('.', decimalSeparator);
    return '$number ${units.largeSymbol}';
  }

  /// How much longer another route takes. Negative if it is faster.
  String timeDifference(Duration difference) {
    final minutes = _roundToMinutes(difference);
    if (minutes == 0) return sameTime;
    return '${minutes > 0 ? '+' : '−'}${minutes.abs()} min';
  }

  /// What screen readers say for another route that takes [difference] longer.
  String alternative(Duration difference) {
    final minutes = _roundToMinutes(difference);
    final time = duration(Duration(minutes: minutes.abs()));
    return '$anotherRoute, ${switch (minutes) {
      0 => sameTime,
      > 0 => longer(time),
      _ => shorter(time),
    }}';
  }

  static int _roundToMinutes(Duration duration) =>
      (duration.inSeconds / 60).round();

  /// The start of the text for [alternative].
  String get anotherRoute => 'Another route';

  /// The end of the text for an [alternative] that takes [time] longer.
  String longer(String time) => '$time longer';

  /// The end of the text for an [alternative] that takes [time] less.
  String shorter(String time) => '$time shorter';

  /// Shown for another route that takes about the same time.
  String get sameTime => 'Same time';

  /// An elevation, or a change of it, of [meters].
  String elevation(double meters) => units.isImperial
      ? '${(meters / 0.3048).round()} ft'
      : '${meters.round()} m';

  /// What screen readers say for the elevations of a route, with the formatted
  /// [ascent] and [descent].
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent uphill, $descent downhill';

  /// A time span, such as the rest of the trip.
  String duration(Duration duration) {
    final minutes = (duration.inSeconds / 60).ceil();
    return minutes < 60
        ? '$minutes min'
        : '${minutes ~/ 60} h ${minutes % 60} min';
  }

  /// A time of day, such as the one of the arrival.
  String time(DateTime time, {required bool use24HourFormat}) {
    final minute = time.minute.toString().padLeft(2, '0');
    if (use24HourFormat) return '${time.hour}:$minute';
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '$hour:$minute ${time.hour < 12 ? 'AM' : 'PM'}';
  }
}
