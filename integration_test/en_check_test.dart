// 영어 화면 네 곳 확인(12-10 uk, READY/EN_SCREEN_CHECK.md) — 언어감각·어근/활용·커리큘럼·글자 소리를 영어 화면으로 찍는다.
// 실행: python3 tools/pane_shots.py <시뮬레이터 UDID> <출력폴더> integration_test/en_check_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:italian_universe/core/l10n.dart';
import 'package:italian_universe/data/db/app_database.dart';
import 'package:italian_universe/data/db/seed_loader.dart';
import 'package:italian_universe/data/entitlement.dart';
import 'package:italian_universe/data/purchase.dart';
import 'package:italian_universe/services/curriculum_service.dart';
import 'package:italian_universe/main.dart';
import 'package:italian_universe/screens/alphabet_screen.dart';
import 'package:italian_universe/screens/curriculum_screen.dart';
import 'package:italian_universe/screens/sense_course_screen.dart';
import 'package:italian_universe/services/achievement_service.dart';
import 'package:italian_universe/services/dialogue_service.dart';
import 'package:italian_universe/services/ko_reading.dart';
import 'package:italian_universe/services/it_phonetics.dart';
import 'package:italian_universe/services/learner_prefs.dart';
import 'package:italian_universe/widgets/it_sound_sheet.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<void> wait(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester t, String name) async {
    await wait(t, 2500);
    // ignore: avoid_print
    print('SHOT:$name');
    await wait(t, 2500);
  }

  NavigatorState nav(WidgetTester t) => t.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> open(WidgetTester t, String name, Widget w, {int ms = 2500}) async {
    nav(t).push(MaterialPageRoute(builder: (_) => w));
    await wait(t, ms);
    await shot(t, name);
    nav(t).pop();
    await wait(t, 1200);
  }

  // 열고 → 찍고 → 위로 밀어 아래쪽을 한 장 더 → 닫기
  Future<void> open2(WidgetTester t, String name, String name2, Widget w, Type scrollIn, {int ms = 2500}) async {
    nav(t).push(MaterialPageRoute(builder: (_) => w));
    await wait(t, ms);
    await shot(t, name);
    try {
      await t.drag(find.byType(scrollIn).first, const Offset(0, -520));
    } catch (_) {}
    await shot(t, name2);
    nav(t).pop();
    await wait(t, 1200);
  }

  testWidgets('en check', timeout: const Timeout(Duration(minutes: 15)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await UiLang.set('en');
    await LearnerPrefs.load();
    await LearnerPrefs.setName('');
    await AchievementService.instance.load();
    Entitlement.premiumOverride = false;
    await Purchase.configure('it', const [Plan('lang_it_1m', 1)]);
    await CurriculumService.instance.ensureLoaded();
    await DialogueService.instance.ensureLoaded();
    await t.pumpWidget(const ItalianUniverseApp(syncFirst: false));
    await wait(t, 4000);
    await open2(t, 'e1_sense_list', 'e1b_sense_list_more', const SenseCourseScreen(), ListView, ms: 3500);
    nav(t).push(MaterialPageRoute(builder: (_) => const SenseLessonScreen(index: 0)));
    await wait(t, 4000);
    await shot(t, 'e2_sense_lesson_top');
    for (final n in ['e2b_sense_lesson_body', 'e2c_sense_lesson_body2']) {
      try {
        await t.drag(find.byType(ListView).last, const Offset(0, -600));
      } catch (_) {}
      await shot(t, n);
    }
    nav(t).pop();
    await wait(t, 1200);
    await open(t, 'e3_curriculum', const CurriculumScreen(), ms: 3500);
    await open(t, 'e4_alphabet', const AlphabetScreen());
    showItSoundSheet(nav(t).context, sound: kItSoundGroups[2].sounds.first, color: const Color(0xFF5B8C2A));
    await wait(t, 2500);
    await shot(t, 'e4b_sound_detail');
    try {
      await t.drag(find.byType(ItSoundSheet).first, const Offset(0, -420));
    } catch (_) {}
    await shot(t, 'e4c_sound_detail_bottom');
    nav(t).pop();
    await wait(t, 1200);
    await shot(t, 'e5_home');
    await UiLang.set('ko');
  });
}
