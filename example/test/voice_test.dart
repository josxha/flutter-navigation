import 'package:flutter_test/flutter_test.dart';
import 'package:navigation_example/voice.dart';

void main() {
  String? best(List<(String, String)> voices, String language) => bestVoice([
    for (final (name, locale) in voices) {'name': name, 'locale': locale},
  ], language)?.name;

  test('prefers natural voices over those of Windows', () {
    const windows = [
      ('Microsoft Hedda - German (Germany)', 'de-DE'),
      ('Microsoft David - English (United States)', 'en-US'),
    ];
    const chrome = [
      ...windows,
      ('Google UK English Female', 'en-GB'),
      ('Google US English', 'en-US'),
    ];
    const edge = [
      ...windows,
      ('Microsoft Ana Online (Natural) - English (United States)', 'en-US'),
      ('Microsoft Aria Online (Natural) - English (United States)', 'en-US'),
    ];
    expect(best(windows, 'en-US'), contains('David'));
    expect(best(chrome, 'en-US'), 'Google US English');
    expect(best(edge, 'en-US'), contains('Aria'));
    expect(best(edge, 'de-DE'), contains('Hedda'));
  });

  test('uses another region, but never another language', () {
    expect(best([('a', 'de-DE'), ('b', 'pt_BR')], 'pt-PT'), 'b');
    expect(best([('a', 'de-DE')], 'en-US'), isNull);
  });

  test('prefers the better voices of Apple', () {
    final voice = bestVoice([
      {'name': 'Samantha', 'locale': 'en-US', 'quality': 'default'},
      {'name': 'Ava', 'locale': 'en-US', 'quality': 'premium'},
      {'name': 'Zoe', 'locale': 'en-US', 'quality': 'enhanced'},
    ], 'en-US');
    expect(voice?.name, 'Ava');
  });
}
