import 'package:flutter/material.dart';
import 'package:italian_universe/services/ko_reading.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/l10n.dart';

void main() {
  tearDown(() => UiLang.setForTest('ko', const {}));

  test('화면 언어 29개 — 한국어 + 번역 28개, 가르치는 이탈리아어는 없고 베트남어가 있다', () {
    final codes = [for (final l in UiLang.langs) l.$1];
    expect(codes.length, 29);
    expect(codes.first, 'ko');
    expect(codes, isNot(contains('it')));
    expect(codes, containsAll(['en', 'ja', 'zh-Hant', 'vi', 'nl']));
    // 12-13 추가 8개는 끝에, 아랍어·페르시아어만 RTL
    expect(codes.skip(21).toList(), ['zh-Hans', 'ru', 'tr', 'pl', 'hu', 'el', 'ar', 'fa']);
    expect(codes.where(UiLang.isRtl).toList(), ['ar', 'fa']);
    expect(arrowFwd, '→');
  });

  test('묶음에 있으면 번역, 없으면 한국어 그대로 — 자리표도 채운다', () {
    UiLang.setForTest('en', UiLang.parse('{"s":{"건너뛰기":"Skip","배지 {0} / {1}":"Badges {0} / {1}","빈 값":""}}'));
    expect(tr('건너뛰기'), 'Skip');
    expect(trf('배지 {0} / {1}', [3, 20]), 'Badges 3 / 20');
    expect(tr('묶음에 없는 말'), '묶음에 없는 말');
    expect(tr('빈 값'), '빈 값');
  });

  test('앱 안 번역 묶음: 원본에 있는 키만, 자리표가 원문과 같고 한글이 남지 않음', () {
    final src = ((json.decode(File('data/i18n/ui_src.json').readAsStringSync()) as Map)['s'] as List).toSet();
    final ph = RegExp(r'\{\d+\}');
    final dir = Directory('assets/data/i18n');
    if (!dir.existsSync()) return;
    for (final f in dir.listSync().whereType<File>()) {
      final s = UiLang.parse(f.readAsStringSync());
      for (final e in s.entries) {
        expect(src, contains(e.key), reason: '${f.path} ${e.key}');
        expect(ph.allMatches(e.value).map((m) => m[0]).toList()..sort(), ph.allMatches(e.key).map((m) => m[0]).toList()..sort(), reason: '${f.path} ${e.key}');
        // 남아도 되는 한글은 발음 설명의 소리 예시(원문에 있던 짧은 글자)뿐 — tools/i18n/pack_ui.py sound_only 와 같은 규칙
        final runs = RegExp('[가-힣]+').allMatches(e.value).map((m) => m[0]!).toList();
        expect(runs.every((r) => r.length <= 5 && e.key.contains(r)), isTrue, reason: '${f.path} ${e.key}');
        expect(runs.fold<int>(0, (a, r) => a + r.length) * 2 < e.value.length || runs.isEmpty, isTrue, reason: '${f.path} ${e.key}');
      }
    }
  });

  testWidgets('한글 독음은 번역 언어에서 숨긴다', (t) async {
    KoReadingPrefs.show.value = true;
    UiLang.setForTest('en', const {});
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: KoReadingText('차오'))));
    expect(find.text('차오'), findsNothing);
    expect(KoReadingPrefs.on, isFalse);
    UiLang.setForTest('ko', const {});
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: KoReadingText('차오', key: ValueKey('k')))));
    expect(find.text('차오'), findsOneWidget);
    KoReadingPrefs.show.value = false;
  });
}
