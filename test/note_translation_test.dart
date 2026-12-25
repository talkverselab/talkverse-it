import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/ui_lang.dart';

/// 회화의 뜻·메모가 모든 화면 언어로 옮겨지는지 — 숫자나 「 로 시작하는 메모도(uk 요청 12-26).
void main() {
  tearDown(() => UiLang.setForTest('ko', const {}));

  test('회화 뜻·메모에 옮기지 못한 한국어가 없다', () {
    final hangul = RegExp('[가-힣]');
    final src = <String>{};
    void walk(dynamic o) {
      if (o is List) {
        o.forEach(walk);
      } else if (o is Map) {
        for (final k in const ['ko', 'note']) {
          if (o[k] is String && hangul.hasMatch(o[k] as String)) src.add(o[k] as String);
        }
        o.values.forEach(walk);
      }
    }

    for (final f in Directory('assets/data/dialogues').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.json'))) {
      walk(json.decode(f.readAsStringSync()));
    }
    expect(src.length, greaterThan(3000));
    final left = <String>[];
    for (final (code, _, _) in UiLang.langs) {
      if (code == 'ko') continue;
      UiLang.setForTest(code, UiLang.parse(File('assets/data/i18n/$code.json').readAsStringSync()), content: {
        for (final f in Directory('data/i18n/content_tr/$code').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
          ...Map<String, String>.from(json.decode(f.readAsStringSync()) as Map),
      });
      for (final k in src) {
        if (hangul.hasMatch(UiLang.deep(k) as String) || hangul.hasMatch(UiLang.tr(k))) left.add('$code: $k → ${UiLang.deep(k)}');
      }
    }
    expect(left, isEmpty);
  });
}
