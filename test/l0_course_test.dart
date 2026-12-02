import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:italian_universe/screens/l0_course_screen.dart';
import 'package:italian_universe/services/l0_audio.dart';

void main() {
  test('L0 자주 쓰는 문장 — 10일 × 20문장, id 겹침 없음, 뜻·독음 있음', () {
    final days = L0Course.parse(File('assets/data/sentences/l0_sentences_it.json').readAsStringSync());
    expect(days.length, 10);
    expect(days.every((d) => d.length == L0Course.perDay), isTrue);
    final all = [for (final d in days) ...d];
    expect({for (final x in all) x.id}.length, all.length);
    expect({for (final x in all) x.it}.length, all.length);
    expect(all.every((x) => x.it.isNotEmpty && x.ko.isNotEmpty && x.rd.isNotEmpty), isTrue);
  });

  test('녹음은 문장 글자로 찾는다 — l0_ 편만, 구두점·대소문자 무시', () {
    final m = L0Audio.index('{"base":"https://x/","items":[{"episode":"l0_day1","turn":1,"voice":"f","key":"audio/it/l0/a.mp4","text":"Sì, lo so."},{"episode":"r1_life_a1","turn":1,"voice":"f","key":"audio/it/b.mp4","text":"Ciao!"}]}');
    expect(m[L0Audio.norm('sì lo so')], 'https://x/audio/it/l0/a.mp4');
    expect(m.containsKey(L0Audio.norm('Ciao!')), isFalse);
  });

  test('달성률 한마디는 낮아도 칭찬', () {
    for (final p in [0, 30, 60, 100]) {
      expect(L0Course.praise(p), isNotEmpty);
    }
  });

  testWidgets('2일차는 누적 복습부터 — 달성률을 보고 오늘 문장으로, 폰 폭에서 넘치지 않음', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final days = L0Course.parse(File('assets/data/sentences/l0_sentences_it.json').readAsStringSync());
    await t.pumpWidget(MaterialApp(home: L0DayScreen(day: 2, days: days)));
    await t.pumpAndSettle();
    expect(find.text('2일차 · 누적 복습'), findsOneWidget);
    expect(find.text(days[0][0].ko), findsOneWidget);
    expect(find.text(days[0][0].it), findsNothing); // 뒤집기 전에는 답이 안 보인다
    await t.scrollUntilVisible(find.byKey(const ValueKey('l0-rate')), 600, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const ValueKey('l0-rate')));
    await t.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('l0-to-today')));
    await t.pumpAndSettle();
    expect(find.text('2일차 · 오늘 문장'), findsOneWidget);
    expect(find.text(days[1][0].it), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
