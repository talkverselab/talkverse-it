import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:italian_universe/screens/l0_course_screen.dart';
import 'package:italian_universe/services/l0_audio.dart';
import 'package:italian_universe/widgets/l0_map.dart';

List<L0Set> _sets() => L0Course.arrange(
    L0Course.parseItems(File('assets/data/sentences/l0_sentences_it.json').readAsStringSync()), File('assets/data/sentences/l0_situations.json').readAsStringSync());

void main() {
  test('200문장이 상황 묶음 16개에 한 번씩 — 묶음마다 새 단어와 문법 한 장', () {
    final sets = _sets();
    expect(sets.length, 16);
    final ids = [for (final s in sets) ...s.items.map((x) => x.id)];
    expect(ids.length, 200);
    expect(ids.toSet().length, 200);
    expect(sets.every((s) => s.items.length >= 11 && s.items.length <= 13), isTrue);
    expect(sets.every((s) => s.words.isNotEmpty && s.grammar.isNotEmpty && s.title.isNotEmpty), isTrue);
    expect(sets.every((s) => s.items.every((x) => x.it.isNotEmpty && x.ko.isNotEmpty)), isTrue);
  });

  test('묶음 표가 문장과 어긋나면 차례대로 12문장씩', () {
    final all = L0Course.parseItems(File('assets/data/sentences/l0_sentences_it.json').readAsStringSync());
    final sets = L0Course.arrange(all, '{"sets":[{"id":"a","ids":["s001"]}]}');
    expect(sets.length, 17);
    expect(sets.first.items.length, 12);
    expect(L0Course.arrange(all, null).length, 17);
  });

  test('옛 일차 마침은 문장이 모두 그 안에 든 묶음으로 옮긴다', () {
    final sets = _sets();
    expect(L0Course.migrate(sets, {}), isEmpty);
    expect(L0Course.migrate(sets, {for (var i = 1; i <= 10; i++) i}).length, 16);
    final part = L0Course.migrate(sets, {1, 2, 3});
    for (final s in sets) {
      final inside = s.items.every((x) => int.parse(x.id.substring(1)) <= 60);
      expect(part.contains(s.id), inside);
    }
  });

  test('녹음은 문장 글자로 찾는다 — l0_ 편만, 구두점·대소문자 무시', () {
    final m = L0Audio.index('{"base":"https://x/","items":[{"episode":"l0_day1","turn":1,"voice":"f","key":"audio/it/l0/a.mp4","text":"Sì, lo so."},{"episode":"r1_life_a1","turn":1,"voice":"f","key":"audio/it/b.mp4","text":"Ciao!"}]}');
    expect(m[L0Audio.norm('sì lo so')], 'https://x/audio/it/l0/a.mp4');
    expect(m.length, 1);
    final m2 = L0Audio.index('{"items":[{"episode":"sense_s1","turn":1,"voice":"f","key":"audio/it/sense_s1/01_f.mp4","text":"Un caffè, per favore."},{"episode":"gram_l1","turn":1,"voice":"f","key":"g.mp4","text":"Sono qui."}]}');
    expect(m2.length, 2); // 언어감각·문법 강의 예문도 같은 방식
  });

  test('달성률 한마디는 낮아도 칭찬', () {
    for (final p in [0, 30, 50, 80, 100]) {
      expect(L0Course.praise(p), isNotEmpty);
    }
  });

  testWidgets('둘째 묶음: 새 단어 → 문법 한 장 → 문장 → 플래시카드 → 달성률 → 말하기, 폰 폭에서 넘치지 않음', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final sets = _sets();
    await t.pumpWidget(MaterialApp(home: L0DayScreen(day: 2, sets: sets)));
    await t.pumpAndSettle();
    final sc = find.byType(Scrollable).first;
    expect(find.text(sets[1].words.first.it), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const ValueKey('l0-next-words')), 400, scrollable: sc);
    await t.tap(find.byKey(const ValueKey('l0-next-words')));
    await t.pumpAndSettle();
    expect(find.text(sets[1].grammarTitle), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const ValueKey('l0-next-grammar')), 400, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const ValueKey('l0-next-grammar')));
    await t.pumpAndSettle();
    expect(find.text(sets[1].items.first.it), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const ValueKey('l0-to-cards')), 400, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const ValueKey('l0-to-cards')));
    await t.pumpAndSettle();
    expect(find.text(sets[1].items.first.ko), findsOneWidget);
    expect(find.text(sets[1].items.first.it), findsNothing); // 뒤집기 전에는 답이 안 보인다
    await t.tap(find.byKey(const ValueKey('l0-rate')));
    await t.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('l0-to-speak')));
    await t.pumpAndSettle();
    expect(find.byKey(ValueKey('l0-mic-${sets[1].items.first.id}')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('동네 지도: 묶음마다 있는 장소에 걸리고, 장소 10곳 모두 묶음이 있다(핀 자리는 한국어앱 그대로)', () {
    final places = L0Place.parse(File('assets/data/map_places.json').readAsStringSync());
    final ids = {for (final p in places) p.id};
    expect(ids, {'home', 'store', 'cafe', 'office', 'school', 'subway', 'restaurant', 'hospital', 'park', 'bus'});
    final sets = _sets();
    for (final x in sets) {
      expect(ids, contains(L0Course.mapOf[x.id]), reason: x.id);
    }
    expect({for (final x in sets) L0Course.mapOf[x.id]}, ids);
    final ko = L0Place.parse(File('../ko/assets/data/map_places.json').existsSync() ? File('../ko/assets/data/map_places.json').readAsStringSync() : File('assets/data/map_places.json').readAsStringSync());
    for (final p in places) {
      final k = ko.firstWhere((q) => q.id == p.id);
      expect((p.x, p.y), (k.x, k.y), reason: p.id);
    }
  });
}
