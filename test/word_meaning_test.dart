import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/ui_lang.dart';

/// 엉뚱한 뜻이 나오지 않게(uk 요청 12-26) — 화면에 나올 뜻이 낱말 뜻 번역과 같은지, 칩이 문장에 있는 말인지 본다.
void main() {
  final rows = const CsvToListConverter(eol: '\n', shouldParseNumbers: false).convert(File('assets/data/freq/lang_it_top.csv').readAsStringSync());
  final at = {for (final (i, h) in rows.first.indexed) '$h': i};
  final words = [for (final r in rows.skip(1)) ('${r[at['word']!]}', '${r[at['ko']!]}', '${r[at['en']!]}')];
  tearDown(() => UiLang.setForTest('ko', const {}));

  test('낱말 뜻은 모든 화면 언어에서 낱말 뜻 번역 그대로 나온다(화면 문구·다시 찾기에 가로채이지 않는다)', () {
    for (final (code, _, _) in UiLang.langs) {
      if (code == 'ko') continue;
      final ui = UiLang.parse(File('assets/data/i18n/$code.json').readAsStringSync());
      final content = <String, String>{
        for (final f in Directory('data/i18n/content_tr/$code').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
          ...Map<String, String>.from(json.decode(f.readAsStringSync()) as Map),
      };
      final want = Map<String, String>.from(json.decode(File('data/i18n/content_tr/$code/words.json').readAsStringSync()) as Map);
      UiLang.setForTest(code, ui, content: content);
      for (final (w, ko, en) in words) {
        final shown = UiLang.trWord(w, ko, en);
        expect(shown, want['$w\t$ko'], reason: '$code $w');
        expect(UiLang.tr(shown), shown, reason: '$code $w — 옮긴 글자를 다시 찾으면 바뀐다');
      }
    }
  });

  test('회화 칩의 낱말은 문장에 있고, 자주 틀리던 기본형이 없다', () {
    const wrong = {'nonno': 'nonna', 'signore': 'signora', 'salvo': 'salve', 'legge': 'leggi', 'sposo': 'sposa', 'rotta': 'rotta'};
    void walk(dynamic o, String file) {
      if (o is List) {
        for (final v in o) {
          walk(v, file);
        }
      } else if (o is Map) {
        if (o['lemmas'] is List && o['it'] is String) {
          for (final l in o['lemmas'] as List) {
            final s = '${l[0]}', b = '${l[1]}';
            expect(RegExp('(?<![\\p{L}])${RegExp.escape(s)}(?![\\p{L}])', unicode: true, caseSensitive: false).hasMatch(o['it'] as String), isTrue, reason: '$file: $s — ${o['it']}');
            expect(wrong[b]?.split('|').contains(s.toLowerCase()) ?? false, isFalse, reason: '$file: $s → $b');
          }
        }
        for (final v in o.values) {
          walk(v, file);
        }
      }
    }

    for (final f in Directory('assets/data/dialogues').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.json'))) {
      walk(json.decode(f.readAsStringSync()), f.path);
    }
  });
}
