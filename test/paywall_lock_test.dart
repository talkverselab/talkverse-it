import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/data/entitlement.dart';
import 'package:italian_universe/services/curriculum_service.dart';
import 'package:italian_universe/services/dialogue_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 이용권 잠금 경계(PAYWALL_SPEC §2·§5): 1단계 열림 · 2단계 잠김 · 이용권 있으면 열림.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('paywall');
    SharedPreferences.setMockInitialValues({});
    Entitlement.premiumOverride = false;
    CurriculumService.instance
      ..resetForTest()
      ..cacheDirOverride = dir
      ..fetchOverride = (_) async => null;
    await CurriculumService.instance.ensureLoaded();
  });
  tearDown(() {
    Entitlement.premiumOverride = null;
    dir.deleteSync(recursive: true);
  });

  test('앱 안 커리큘럼 JSON rev 4 — 1단계만 무료, freeSteps 2 · freeSenseLevels 5', () {
    final c = CurriculumService.instance;
    expect(c.configRev, greaterThanOrEqualTo(4));
    expect(c.stages.where((s) => s.free).map((s) => s.id), ['1']);
    expect(c.freeSteps, 2);
    expect(c.freeSenseLevels, 5);
  });

  test('이용권 없음: 무료 표시가 있는 회화(L1 절반 33편·L2~L4 다섯 편씩)·문법 1~2·언어감각 S1~S5 만 열림', () {
    expect(Entitlement.stageOpen('1'), isTrue);
    expect(Entitlement.stageOpen('2'), isFalse);
    expect(Entitlement.stageOpen('5'), isFalse);
    final svc = DialogueService.instance;
    // 필수 회화(series) 10편은 모두 무료라 따로 센다
    int open(List<String> rs) => [for (final r in rs) ...svc.list(region: r)].where((d) => d.series == null && Entitlement.dialogueOpen(d)).length;
    final tv = svc.seriesList('토크버스 필수 회화');
    expect(tv.length, 10);
    expect(tv.every(Entitlement.dialogueOpen), isTrue);
    expect(open(['R0', 'R1']), 33); // L1 = 레벨 0·1, 66편(옛 26 + 새 40)의 절반
    expect(open(['R2']), 5);
    expect(open(['R3']), 5);
    expect(open(['R4', 'R5']), 5);
    expect(svc.list().where(Entitlement.dialogueOpen).every((d) => d.free), isTrue);
    expect(Entitlement.grammarStepOpen(2), isTrue);
    expect(Entitlement.grammarStepOpen(3), isFalse);
    expect(Entitlement.senseLevelOpen(5), isTrue);
    expect(Entitlement.senseLevelOpen(6), isFalse);
  });

  test('이용권 있으면 전부 열림', () {
    Entitlement.premiumOverride = true;
    expect(Entitlement.stageOpen('2'), isTrue);
    expect(DialogueService.instance.list(region: 'R5').every(Entitlement.dialogueOpen), isTrue);
    expect(Entitlement.grammarStepOpen(10), isTrue);
    expect(Entitlement.senseLevelOpen(10), isTrue);
  });
}
