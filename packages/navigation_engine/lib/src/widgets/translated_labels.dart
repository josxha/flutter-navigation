import 'package:navigation_engine/src/incident.dart';
import 'package:navigation_engine/src/instruction.dart';
import 'package:navigation_engine/src/route_section.dart';
import 'package:navigation_engine/src/widgets/navigation_labels.dart';

/// The texts of the widgets in German.
///
/// {@category Languages and units}
class const GermanLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Ziel erreicht';

  @override
  String get destination => 'Dein Ziel';

  @override
  String roundaboutExit(int number) => '$number. Ausfahrt';

  @override
  String get roundabout => 'Kreisverkehr';

  @override
  String get keepLeft => 'Links halten';

  @override
  String get keepRight => 'Rechts halten';

  @override
  String get goStraight => 'Geradeaus';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Wenden',
    .sharpRight => 'Scharf rechts abbiegen',
    .right => 'Rechts abbiegen',
    .slightRight => 'Leicht rechts abbiegen',
    .straight => goStraight,
    .slightLeft => 'Leicht links abbiegen',
    .left => 'Links abbiegen',
    .sharpLeft => 'Scharf links abbiegen',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Spur ${active.join(', ')} von $count'
      : 'Spuren ${active.join(', ')} von $count';

  @override
  String get rerouting => 'Neue Route wird gesucht';

  @override
  String get offRoute => 'Zurück zur Route';

  @override
  String get wrongWay => 'Falsche Richtung';

  @override
  String get trafficJam => 'Stau';

  @override
  String get heavyTraffic => 'Dichter Verkehr';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Unfall',
    .congestion => heavyTraffic,
    .construction => 'Baustelle',
    .disabledVehicle => 'Pannenfahrzeug',
    .laneRestriction => 'Spur gesperrt',
    .plannedEvent => 'Veranstaltung',
    .roadClosure => 'Straße gesperrt',
    .roadHazard => 'Gefahr auf der Straße',
    .weather => 'Schlechtes Wetter',
    .massTransit || .miscellaneous || .otherNews => 'Störung',
  };

  @override
  String get tollBooth => 'Mautstelle';

  @override
  String border(String country) => 'Grenze ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Autobahn',
    .toll => 'Maut',
    .tunnel => 'Tunnel',
    .ferry => 'Fähre',
    .restricted => 'Eingeschränkte Straße',
  };

  @override
  String get weakGps => 'Schwaches GPS-Signal';

  @override
  String get noGps => 'Kein GPS-Signal';

  @override
  String get waitingForLocation => 'Warte auf deinen Standort';

  @override
  String get end => 'Navigation beenden';

  @override
  String get start => 'Navigation starten';

  @override
  String get mute => 'Stimme ausschalten';

  @override
  String get unmute => 'Stimme einschalten';

  @override
  String get overview => 'Ganze Route zeigen';

  @override
  String get recenter => 'Meinem Standort folgen';

  @override
  String get zoomIn => 'Vergrößern';

  @override
  String get zoomOut => 'Verkleinern';

  @override
  String get showSteps => 'Nächste Schritte zeigen';

  @override
  String get hideSteps => 'Nächste Schritte ausblenden';

  @override
  String get speedLimit => 'Tempolimit';

  @override
  String get yourSpeed => 'Deine Geschwindigkeit';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent bergauf, $descent bergab';

  @override
  String get sameTime => 'Gleiche Zeit';

  @override
  String get anotherRoute => 'Andere Route';

  @override
  String longer(String time) => '$time länger';

  @override
  String shorter(String time) => '$time kürzer';
}

/// The texts of the widgets in Spanish.
///
/// {@category Languages and units}
class const SpanishLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Has llegado';

  @override
  String get destination => 'Tu destino';

  @override
  String roundaboutExit(int number) => 'Salida $number';

  @override
  String get roundabout => 'Rotonda';

  @override
  String get keepLeft => 'Mantente a la izquierda';

  @override
  String get keepRight => 'Mantente a la derecha';

  @override
  String get goStraight => 'Sigue recto';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Da la vuelta',
    .sharpRight => 'Gira bruscamente a la derecha',
    .right => 'Gira a la derecha',
    .slightRight => 'Gira ligeramente a la derecha',
    .straight => goStraight,
    .slightLeft => 'Gira ligeramente a la izquierda',
    .left => 'Gira a la izquierda',
    .sharpLeft => 'Gira bruscamente a la izquierda',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Carril ${active.join(', ')} de $count'
      : 'Carriles ${active.join(', ')} de $count';

  @override
  String get rerouting => 'Buscando una nueva ruta';

  @override
  String get offRoute => 'Vuelve a la ruta';

  @override
  String get wrongWay => 'Dirección equivocada';

  @override
  String get trafficJam => 'Atasco';

  @override
  String get heavyTraffic => 'Tráfico denso';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Accidente',
    .congestion => heavyTraffic,
    .construction => 'Obras',
    .disabledVehicle => 'Vehículo averiado',
    .laneRestriction => 'Carril cerrado',
    .plannedEvent => 'Evento',
    .roadClosure => 'Carretera cortada',
    .roadHazard => 'Peligro en la carretera',
    .weather => 'Mal tiempo',
    .massTransit || .miscellaneous || .otherNews => 'Incidencia',
  };

  @override
  String get tollBooth => 'Peaje';

  @override
  String border(String country) => 'Frontera ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Autopista',
    .toll => 'Peajes',
    .tunnel => 'Túnel',
    .ferry => 'Ferri',
    .restricted => 'Vía restringida',
  };

  @override
  String get weakGps => 'Señal GPS débil';

  @override
  String get noGps => 'Sin señal GPS';

  @override
  String get waitingForLocation => 'Esperando tu ubicación';

  @override
  String get end => 'Terminar la navegación';

  @override
  String get start => 'Iniciar la navegación';

  @override
  String get mute => 'Silenciar la voz';

  @override
  String get unmute => 'Activar la voz';

  @override
  String get overview => 'Mostrar toda la ruta';

  @override
  String get recenter => 'Seguir mi ubicación';

  @override
  String get zoomIn => 'Acercar';

  @override
  String get zoomOut => 'Alejar';

  @override
  String get showSteps => 'Mostrar los próximos pasos';

  @override
  String get hideSteps => 'Ocultar los próximos pasos';

  @override
  String get speedLimit => 'Límite de velocidad';

  @override
  String get yourSpeed => 'Tu velocidad';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent de subida, $descent de bajada';

  @override
  String get sameTime => 'Mismo tiempo';

  @override
  String get anotherRoute => 'Otra ruta';

  @override
  String longer(String time) => '$time más';

  @override
  String shorter(String time) => '$time menos';
}

/// The texts of the widgets in French.
///
/// {@category Languages and units}
class const FrenchLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Vous êtes arrivé';

  @override
  String get destination => 'Votre destination';

  @override
  String roundaboutExit(int number) => 'Sortie $number';

  @override
  String get roundabout => 'Rond-point';

  @override
  String get keepLeft => 'Restez à gauche';

  @override
  String get keepRight => 'Restez à droite';

  @override
  String get goStraight => 'Continuez tout droit';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Faites demi-tour',
    .sharpRight => 'Tournez franchement à droite',
    .right => 'Tournez à droite',
    .slightRight => 'Tournez légèrement à droite',
    .straight => goStraight,
    .slightLeft => 'Tournez légèrement à gauche',
    .left => 'Tournez à gauche',
    .sharpLeft => 'Tournez franchement à gauche',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Voie ${active.join(', ')} sur $count'
      : 'Voies ${active.join(', ')} sur $count';

  @override
  String get rerouting => 'Recherche d’un nouvel itinéraire';

  @override
  String get offRoute => 'Revenez sur l’itinéraire';

  @override
  String get wrongWay => 'Mauvaise direction';

  @override
  String get trafficJam => 'Bouchon';

  @override
  String get heavyTraffic => 'Circulation dense';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Accident',
    .congestion => heavyTraffic,
    .construction => 'Travaux',
    .disabledVehicle => 'Véhicule en panne',
    .laneRestriction => 'Voie fermée',
    .plannedEvent => 'Événement',
    .roadClosure => 'Route fermée',
    .roadHazard => 'Danger sur la route',
    .weather => 'Mauvais temps',
    .massTransit || .miscellaneous || .otherNews => 'Perturbation',
  };

  @override
  String get tollBooth => 'Péage';

  @override
  String border(String country) => 'Frontière ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Autoroute',
    .toll => 'Péages',
    .tunnel => 'Tunnel',
    .ferry => 'Ferry',
    .restricted => 'Route à accès restreint',
  };

  @override
  String get weakGps => 'Signal GPS faible';

  @override
  String get noGps => 'Pas de signal GPS';

  @override
  String get waitingForLocation => 'En attente de votre position';

  @override
  String get end => 'Terminer la navigation';

  @override
  String get start => 'Démarrer la navigation';

  @override
  String get mute => 'Désactiver la voix';

  @override
  String get unmute => 'Activer la voix';

  @override
  String get overview => 'Afficher tout l’itinéraire';

  @override
  String get recenter => 'Suivre ma position';

  @override
  String get zoomIn => 'Zoom avant';

  @override
  String get zoomOut => 'Zoom arrière';

  @override
  String get showSteps => 'Afficher les prochaines étapes';

  @override
  String get hideSteps => 'Masquer les prochaines étapes';

  @override
  String get speedLimit => 'Limitation de vitesse';

  @override
  String get yourSpeed => 'Votre vitesse';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent de montée, $descent de descente';

  @override
  String get sameTime => 'Même durée';

  @override
  String get anotherRoute => 'Autre itinéraire';

  @override
  String longer(String time) => '$time de plus';

  @override
  String shorter(String time) => '$time de moins';
}

/// The texts of the widgets in Italian.
///
/// {@category Languages and units}
class const ItalianLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Sei arrivato';

  @override
  String get destination => 'La tua destinazione';

  @override
  String roundaboutExit(int number) => 'Uscita $number';

  @override
  String get roundabout => 'Rotatoria';

  @override
  String get keepLeft => 'Mantieni la sinistra';

  @override
  String get keepRight => 'Mantieni la destra';

  @override
  String get goStraight => 'Prosegui dritto';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Fai inversione',
    .sharpRight => 'Svolta bruscamente a destra',
    .right => 'Svolta a destra',
    .slightRight => 'Svolta leggermente a destra',
    .straight => goStraight,
    .slightLeft => 'Svolta leggermente a sinistra',
    .left => 'Svolta a sinistra',
    .sharpLeft => 'Svolta bruscamente a sinistra',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Corsia ${active.join(', ')} di $count'
      : 'Corsie ${active.join(', ')} di $count';

  @override
  String get rerouting => 'Ricerca di un nuovo percorso';

  @override
  String get offRoute => 'Torna sul percorso';

  @override
  String get wrongWay => 'Direzione sbagliata';

  @override
  String get trafficJam => 'Coda';

  @override
  String get heavyTraffic => 'Traffico intenso';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Incidente',
    .congestion => heavyTraffic,
    .construction => 'Lavori in corso',
    .disabledVehicle => 'Veicolo in panne',
    .laneRestriction => 'Corsia chiusa',
    .plannedEvent => 'Evento',
    .roadClosure => 'Strada chiusa',
    .roadHazard => 'Pericolo sulla strada',
    .weather => 'Maltempo',
    .massTransit || .miscellaneous || .otherNews => 'Disagi',
  };

  @override
  String get tollBooth => 'Casello';

  @override
  String border(String country) => 'Confine ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Autostrada',
    .toll => 'Pedaggi',
    .tunnel => 'Galleria',
    .ferry => 'Traghetto',
    .restricted => 'Strada ad accesso limitato',
  };

  @override
  String get weakGps => 'Segnale GPS debole';

  @override
  String get noGps => 'Nessun segnale GPS';

  @override
  String get waitingForLocation => 'In attesa della tua posizione';

  @override
  String get end => 'Termina la navigazione';

  @override
  String get start => 'Avvia la navigazione';

  @override
  String get mute => 'Disattiva la voce';

  @override
  String get unmute => 'Attiva la voce';

  @override
  String get overview => 'Mostra tutto il percorso';

  @override
  String get recenter => 'Segui la mia posizione';

  @override
  String get zoomIn => 'Ingrandisci';

  @override
  String get zoomOut => 'Riduci';

  @override
  String get showSteps => 'Mostra i prossimi passi';

  @override
  String get hideSteps => 'Nascondi i prossimi passi';

  @override
  String get speedLimit => 'Limite di velocità';

  @override
  String get yourSpeed => 'La tua velocità';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent in salita, $descent in discesa';

  @override
  String get sameTime => 'Stesso tempo';

  @override
  String get anotherRoute => 'Altro percorso';

  @override
  String longer(String time) => '$time in più';

  @override
  String shorter(String time) => '$time in meno';
}

/// The texts of the widgets in Dutch.
///
/// {@category Languages and units}
class const DutchLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Je bent er';

  @override
  String get destination => 'Je bestemming';

  @override
  String roundaboutExit(int number) => 'Afslag $number';

  @override
  String get roundabout => 'Rotonde';

  @override
  String get keepLeft => 'Links aanhouden';

  @override
  String get keepRight => 'Rechts aanhouden';

  @override
  String get goStraight => 'Rechtdoor';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Omkeren',
    .sharpRight => 'Scherp rechtsaf',
    .right => 'Rechtsaf',
    .slightRight => 'Flauw rechtsaf',
    .straight => goStraight,
    .slightLeft => 'Flauw linksaf',
    .left => 'Linksaf',
    .sharpLeft => 'Scherp linksaf',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Rijstrook ${active.join(', ')} van $count'
      : 'Rijstroken ${active.join(', ')} van $count';

  @override
  String get rerouting => 'Nieuwe route zoeken';

  @override
  String get offRoute => 'Ga terug naar de route';

  @override
  String get wrongWay => 'Verkeerde richting';

  @override
  String get trafficJam => 'File';

  @override
  String get heavyTraffic => 'Druk verkeer';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Ongeval',
    .congestion => heavyTraffic,
    .construction => 'Wegwerkzaamheden',
    .disabledVehicle => 'Voertuig met pech',
    .laneRestriction => 'Rijstrook dicht',
    .plannedEvent => 'Evenement',
    .roadClosure => 'Weg afgesloten',
    .roadHazard => 'Gevaar op de weg',
    .weather => 'Slecht weer',
    .massTransit || .miscellaneous || .otherNews => 'Hinder',
  };

  @override
  String get tollBooth => 'Tolpoort';

  @override
  String border(String country) => 'Grens ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Snelweg',
    .toll => 'Tol',
    .tunnel => 'Tunnel',
    .ferry => 'Veerboot',
    .restricted => 'Weg met beperkte toegang',
  };

  @override
  String get weakGps => 'Zwak gps-signaal';

  @override
  String get noGps => 'Geen gps-signaal';

  @override
  String get waitingForLocation => 'Wachten op je locatie';

  @override
  String get end => 'Navigatie beëindigen';

  @override
  String get start => 'Navigatie starten';

  @override
  String get mute => 'Stem uitzetten';

  @override
  String get unmute => 'Stem aanzetten';

  @override
  String get overview => 'Hele route tonen';

  @override
  String get recenter => 'Mijn locatie volgen';

  @override
  String get zoomIn => 'Inzoomen';

  @override
  String get zoomOut => 'Uitzoomen';

  @override
  String get showSteps => 'Volgende stappen tonen';

  @override
  String get hideSteps => 'Volgende stappen verbergen';

  @override
  String get speedLimit => 'Maximumsnelheid';

  @override
  String get yourSpeed => 'Je snelheid';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent omhoog, $descent omlaag';

  @override
  String get sameTime => 'Even lang';

  @override
  String get anotherRoute => 'Andere route';

  @override
  String longer(String time) => '$time langer';

  @override
  String shorter(String time) => '$time korter';
}

/// The texts of the widgets in Polish.
///
/// {@category Languages and units}
class const PolishLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Jesteś na miejscu';

  @override
  String get destination => 'Twój cel';

  @override
  String roundaboutExit(int number) => 'Zjazd $number';

  @override
  String get roundabout => 'Rondo';

  @override
  String get keepLeft => 'Trzymaj się lewej strony';

  @override
  String get keepRight => 'Trzymaj się prawej strony';

  @override
  String get goStraight => 'Jedź prosto';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Zawróć',
    .sharpRight => 'Skręć ostro w prawo',
    .right => 'Skręć w prawo',
    .slightRight => 'Skręć lekko w prawo',
    .straight => goStraight,
    .slightLeft => 'Skręć lekko w lewo',
    .left => 'Skręć w lewo',
    .sharpLeft => 'Skręć ostro w lewo',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Pas ${active.join(', ')} z $count'
      : 'Pasy ${active.join(', ')} z $count';

  @override
  String get rerouting => 'Szukanie nowej trasy';

  @override
  String get offRoute => 'Wróć na trasę';

  @override
  String get wrongWay => 'Zły kierunek';

  @override
  String get trafficJam => 'Korek';

  @override
  String get heavyTraffic => 'Duży ruch';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Wypadek',
    .congestion => heavyTraffic,
    .construction => 'Roboty drogowe',
    .disabledVehicle => 'Uszkodzony pojazd',
    .laneRestriction => 'Zamknięty pas',
    .plannedEvent => 'Wydarzenie',
    .roadClosure => 'Droga zamknięta',
    .roadHazard => 'Zagrożenie na drodze',
    .weather => 'Zła pogoda',
    .massTransit || .miscellaneous || .otherNews => 'Utrudnienia',
  };

  @override
  String get tollBooth => 'Punkt poboru opłat';

  @override
  String border(String country) => 'Granica ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Autostrada',
    .toll => 'Opłaty drogowe',
    .tunnel => 'Tunel',
    .ferry => 'Prom',
    .restricted => 'Droga z ograniczonym dostępem',
  };

  @override
  String get weakGps => 'Słaby sygnał GPS';

  @override
  String get noGps => 'Brak sygnału GPS';

  @override
  String get waitingForLocation => 'Oczekiwanie na lokalizację';

  @override
  String get end => 'Zakończ nawigację';

  @override
  String get start => 'Rozpocznij nawigację';

  @override
  String get mute => 'Wyłącz głos';

  @override
  String get unmute => 'Włącz głos';

  @override
  String get overview => 'Pokaż całą trasę';

  @override
  String get recenter => 'Śledź moją lokalizację';

  @override
  String get zoomIn => 'Powiększ';

  @override
  String get zoomOut => 'Pomniejsz';

  @override
  String get showSteps => 'Pokaż następne kroki';

  @override
  String get hideSteps => 'Ukryj następne kroki';

  @override
  String get speedLimit => 'Ograniczenie prędkości';

  @override
  String get yourSpeed => 'Twoja prędkość';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent pod górę, $descent w dół';

  @override
  String get sameTime => 'Ten sam czas';

  @override
  String get anotherRoute => 'Inna trasa';

  @override
  String longer(String time) => '$time dłużej';

  @override
  String shorter(String time) => '$time krócej';
}

/// The texts of the widgets in Portuguese, as in Portugal.
///
/// {@category Languages and units}
class const PortugueseLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator = ',',
  super.uses24HourFormat = true,
}) extends NavigationLabels {
  @override
  String get arrived => 'Chegou ao destino';

  @override
  String get destination => 'O seu destino';

  @override
  String roundaboutExit(int number) => 'Saída $number';

  @override
  String get roundabout => 'Rotunda';

  @override
  String get keepLeft => 'Mantenha-se à esquerda';

  @override
  String get keepRight => 'Mantenha-se à direita';

  @override
  String get goStraight => 'Siga em frente';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Inverta a marcha',
    .sharpRight => 'Vire acentuadamente à direita',
    .right => 'Vire à direita',
    .slightRight => 'Vire ligeiramente à direita',
    .straight => goStraight,
    .slightLeft => 'Vire ligeiramente à esquerda',
    .left => 'Vire à esquerda',
    .sharpLeft => 'Vire acentuadamente à esquerda',
  };

  @override
  String lanesOf(List<int> active, int count) => active.length == 1
      ? 'Faixa ${active.join(', ')} de $count'
      : 'Faixas ${active.join(', ')} de $count';

  @override
  String get rerouting => 'A procurar uma nova rota';

  @override
  String get offRoute => 'Volte à rota';

  @override
  String get wrongWay => 'Direção errada';

  @override
  String get trafficJam => 'Engarrafamento';

  @override
  String get heavyTraffic => 'Trânsito intenso';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Acidente',
    .congestion => heavyTraffic,
    .construction => 'Obras na estrada',
    .disabledVehicle => 'Veículo avariado',
    .laneRestriction => 'Via fechada',
    .plannedEvent => 'Evento',
    .roadClosure => 'Estrada cortada',
    .roadHazard => 'Perigo na estrada',
    .weather => 'Mau tempo',
    .massTransit || .miscellaneous || .otherNews => 'Perturbação',
  };

  @override
  String get tollBooth => 'Portagem';

  @override
  String border(String country) => 'Fronteira ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Autoestrada',
    .toll => 'Portagens',
    .tunnel => 'Túnel',
    .ferry => 'Ferry',
    .restricted => 'Estrada de acesso restrito',
  };

  @override
  String get weakGps => 'Sinal GPS fraco';

  @override
  String get noGps => 'Sem sinal GPS';

  @override
  String get waitingForLocation => 'À espera da sua localização';

  @override
  String get end => 'Terminar a navegação';

  @override
  String get start => 'Iniciar a navegação';

  @override
  String get mute => 'Desativar a voz';

  @override
  String get unmute => 'Ativar a voz';

  @override
  String get overview => 'Mostrar toda a rota';

  @override
  String get recenter => 'Seguir a minha localização';

  @override
  String get zoomIn => 'Ampliar';

  @override
  String get zoomOut => 'Reduzir';

  @override
  String get showSteps => 'Mostrar os próximos passos';

  @override
  String get hideSteps => 'Ocultar os próximos passos';

  @override
  String get speedLimit => 'Limite de velocidade';

  @override
  String get yourSpeed => 'A sua velocidade';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent a subir, $descent a descer';

  @override
  String get sameTime => 'Mesmo tempo';

  @override
  String get anotherRoute => 'Outra rota';

  @override
  String longer(String time) => '$time a mais';

  @override
  String shorter(String time) => '$time a menos';
}

/// The texts of the widgets in Portuguese, as in Brazil.
///
/// {@category Languages and units}
class const BrazilianLabels({
  super.units,
  super.speedUnit,
  super.decimalSeparator,
  super.uses24HourFormat,
}) extends PortugueseLabels {
  @override
  String get arrived => 'Você chegou';

  @override
  String get destination => 'Seu destino';

  @override
  String get roundabout => 'Rotatória';

  @override
  String turn(ManeuverModifier modifier) => switch (modifier) {
    .uTurn => 'Faça o retorno',
    .slightRight => 'Vire levemente à direita',
    .slightLeft => 'Vire levemente à esquerda',
    _ => super.turn(modifier),
  };

  @override
  String get rerouting => 'Procurando uma nova rota';

  @override
  String get offRoute => 'Volte para a rota';

  @override
  String get wrongWay => 'Direção errada';

  @override
  String get trafficJam => 'Congestionamento';

  @override
  String get heavyTraffic => 'Trânsito intenso';

  @override
  String incident(IncidentType type) => switch (type) {
    .accident => 'Acidente',
    .congestion => heavyTraffic,
    .construction => 'Obras na pista',
    .disabledVehicle => 'Veículo quebrado',
    .laneRestriction => 'Faixa fechada',
    .plannedEvent => 'Evento',
    .roadClosure => 'Via interditada',
    .roadHazard => 'Perigo na pista',
    .weather => 'Mau tempo',
    .massTransit || .miscellaneous || .otherNews => 'Transtorno',
  };

  @override
  String get tollBooth => 'Pedágio';

  @override
  String border(String country) => 'Fronteira ($country)';

  @override
  String section(RouteSectionType type) => switch (type) {
    .motorway => 'Rodovia',
    .toll => 'Pedágios',
    .tunnel => 'Túnel',
    .ferry => 'Balsa',
    .restricted => 'Via de acesso restrito',
  };

  @override
  String get weakGps => 'Sinal de GPS fraco';

  @override
  String get noGps => 'Sem sinal de GPS';

  @override
  String get waitingForLocation => 'Aguardando sua localização';

  @override
  String get end => 'Encerrar a navegação';

  @override
  String get start => 'Iniciar a navegação';

  @override
  String get recenter => 'Seguir minha localização';

  @override
  String get yourSpeed => 'Sua velocidade';

  @override
  String elevationSummary({required String ascent, required String descent}) =>
      '$ascent de subida, $descent de descida';
}
