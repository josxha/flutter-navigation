import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Speaks with the best voice that the browser or the device has for a
/// language.
class Voice {
  new(String language) {
    _ready = _prepare(language);
  }

  final _tts = FlutterTts();
  late final Future<void> _ready;

  Future<void> speak(String text) => _ignoreMissing(() async {
    await _ready;
    await _tts.speak(text);
  });

  Future<void> stop() => _ignoreMissing(_tts.stop);

  Future<void> _prepare(String language) => _ignoreMissing(() async {
    final voice = bestVoice(await _loadVoices(), language);
    await _tts.setLanguage(voice?.locale ?? language);
    // The default voice of Android is a good one. Browsers have no default for
    // each language.
    if (voice != null && (kIsWeb || voice.rank > 0)) {
      await _tts.setVoice({'name': voice.name, 'locale': voice.locale});
    }
  });

  Future<List<Object?>> _loadVoices() async {
    for (var i = 0; ; i++) {
      final voices = await _tts.getVoices as List<Object?>? ?? const [];
      // Chrome loads its voices after the first call.
      if (voices.isNotEmpty || !kIsWeb || i == 20) return voices;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  // flutter_tts has no Linux version.
  static Future<void> _ignoreMissing(Future<void> Function() call) async {
    try {
      await call();
    } on MissingPluginException catch (_) {}
  }
}

/// The best of [voices], which are those of `FlutterTts.getVoices`, for the
/// [language], such as `en-US`, or null if there is none.
({String name, String locale, int rank})? bestVoice(
  List<Object?> voices,
  String language,
) {
  // Chrome on Android writes en_us.
  String normalize(String locale) => locale.toLowerCase().replaceAll('_', '-');
  final wanted = normalize(language);
  ({String name, String locale, int rank})? best;
  var bestScore = -1;
  for (final voice in voices) {
    if (voice case {'name': final String name, 'locale': final String locale}) {
      final isExact = normalize(locale) == wanted;
      if (!isExact &&
          normalize(locale).split('-').first != wanted.split('-').first) {
        continue;
      }
      final rank = _rankOf(name, voice['quality']);
      final score = 2 * rank + (isExact ? 1 : 0);
      if (score > bestScore) {
        bestScore = score;
        best = (name: name, locale: locale, rank: rank);
      }
    }
  }
  return best;
}

/// How natural a voice sounds. The names are those of the browsers, and
/// [quality] is that of iOS and macOS.
int _rankOf(String name, Object? quality) => switch (name.toLowerCase()) {
  // The voice of a child.
  final name when name.startsWith('microsoft ana ') => 0,
  // The online voices of Edge.
  final name when name.contains('(natural)') => 3,
  final name when quality == 'premium' || name.contains('(premium)') => 3,
  final name when quality == 'enhanced' || name.contains('(enhanced)') => 2,
  // The online voices of Chrome.
  final name when name.startsWith('google ') => 1,
  _ => 0,
};
