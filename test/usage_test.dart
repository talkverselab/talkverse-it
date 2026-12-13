import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/data/entitlement.dart';
import 'package:italian_universe/services/curriculum_service.dart';
import 'package:italian_universe/services/dialogue_service.dart';
import 'package:italian_universe/services/usage.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final pages = ((json.decode(File('tool/usage_catalog.json').readAsStringSync()) as Map)['pages'] as List).cast<Map<String, dynamic>>();
  final tier = {for (final p in pages) p['page'] as String: p['tier']};

  test('화면 목록 — ID 꼴·겹침 없음·언어감각 S1~S5 무료', () {
    final re = RegExp(r'^[\w./:#-]{1,120}$');
    expect(tier.keys.every(re.hasMatch), isTrue);
    expect(tier.length, pages.length);
    expect(tier['sense/L5-talk'], 'free');
    expect(tier['sense/L6-talk'], 'pro');
    expect(tier['grammar/lesson1'], 'free');
  });

  test('회화 편 목록·무료 범위가 앱 잠금과 같다', () async {
    SharedPreferences.setMockInitialValues({});
    Entitlement.premiumOverride = false;
    addTearDown(() => Entitlement.premiumOverride = null);
    final dir = Directory.systemTemp.createTempSync('usage');
    addTearDown(() => dir.deleteSync(recursive: true));
    CurriculumService.instance
      ..resetForTest()
      ..cacheDirOverride = dir
      ..fetchOverride = (_) async => null;
    await CurriculumService.instance.ensureLoaded();
    final all = DialogueService.instance.list();
    expect(all, isNotEmpty);
    for (final d in all) {
      expect(tier[d.id], Entitlement.dialogueOpen(d) ? 'free' : 'pro', reason: d.id);
    }
  });

  test('환불 문구는 스토어 정책을 따른다(「N% 열람하면 환불 안 됨」으로 못 박지 않음, 외부 리뷰 12-13)', () {
    expect(Usage.refundLine(), contains('스토어'));
    expect(Usage.refundLine(40), isNot(contains('%')));
  });
}
