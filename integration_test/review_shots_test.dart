// 심사용 화면 캡처(12-08 uk 공지) — 실제 앱 화면을 화면별로 찍는다. 한국어 화면 기준 + 영어 화면 일부.
// 실행: python3 tools/pane_shots.py <시뮬레이터 UDID> <출력폴더> integration_test/review_shots_test.dart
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
import 'package:italian_universe/screens/about_screen.dart';
import 'package:italian_universe/screens/alphabet_screen.dart';
import 'package:italian_universe/screens/chunk_search_screen.dart';
import 'package:italian_universe/screens/curriculum_screen.dart';
import 'package:italian_universe/screens/custom_script_screen.dart';
import 'package:italian_universe/screens/dialogue_screen.dart';
import 'package:italian_universe/screens/grammar_lesson_screen.dart';
import 'package:italian_universe/screens/l0_course_screen.dart';
import 'package:italian_universe/screens/login_screen.dart';
import 'package:italian_universe/screens/paywall_screen.dart';
import 'package:italian_universe/screens/sense_course_screen.dart';
import 'package:italian_universe/screens/speaking_practice_screen.dart';
import 'package:italian_universe/screens/ui_lang_select_screen.dart';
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

  Future<void> tab(WidgetTester t, String name, String label) async {
    final f = find.descendant(of: find.byType(NavigationBar), matching: find.text(label));
    if (f.evaluate().isEmpty) {
      // ignore: avoid_print
      print('NO TAB $label');
      return;
    }
    await t.tap(f.first);
    await wait(t, 1500);
    await shot(t, name);
  }

  testWidgets('review shots', timeout: const Timeout(Duration(minutes: 25)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await UiLang.set('ko');
    await LearnerPrefs.load();
    await LearnerPrefs.setName('Alex');
    await AchievementService.instance.load();
    Entitlement.premiumOverride = false;
    // 앱 시작 때와 같이 상품 목록을 건다 — 시뮬레이터에서는 스토어가 없어 실패 안내로 넘어간다
    await Purchase.configure('it', const [
      Plan('lang_it_1m', 1),
      Plan('lang_it_3m', 3),
      Plan('lang_it_1y', 12),
      Plan('lang_it_life', 0),
      Plan('all_1y', 12, bundle: true),
      Plan('all_life', 0, bundle: true),
    ]);
    await CurriculumService.instance.ensureLoaded();
    final svc = DialogueService.instance;

    Future<void> run(String lang, {required bool full}) async {
      // 화면 언어가 바뀌면 회화를 그 언어 뜻풀이로 다시 읽는다
      await svc.ensureLoaded();
      final oldEp = svc.byId('r1_life_a1')!; // 옛 회화 — 장면 그림·녹음 있는 편
      final newEp = svc.byId('l1_p6_01')!; // 12-03 새 회화 — 그림 없음, 기기 음성
      final locked = svc.byId('l2_p2_03')!; // 이용권 편
      await t.pumpWidget(const SizedBox());
      await wait(t, 500);
      await t.pumpWidget(const ItalianUniverseApp(syncFirst: false));
      await wait(t, 4000);
      String n(String no, String s) => '${no}_${s}_$lang';
      await shot(t, n('01', 'home'));
      if (full) {
        await tab(t, n('02', 'tab_review'), tr('복습'));
        await tab(t, n('03', 'tab_explore'), tr('탐색'));
        await tab(t, n('04', 'tab_achievements'), tr('달성률'));
        await tab(t, n('05', 'tab_profile'), tr('프로필'));
        await tab(t, n('05b', 'home_again'), tr('배우기'));
        await open(t, n('06', 'l0_course'), const L0CourseScreen());
        final sets = await L0Course.loadSets();
        await open(t, n('07', 'l0_set1_words'), L0DayScreen(day: 1, sets: sets), ms: 3500);
      }
      await open(t, n('08', 'dialogue_home'), const DialogueHomeScreen());
      await open(t, n('09', 'dialogue_list_R1_life'), const DialogueListScreen(region: 'R1', island: 'life'));
      await open2(t, n('10', 'dialogue_old_with_art'), n('10b', 'dialogue_old_lines'), DialogueScreen(dialogue: oldEp), DialogueScreen, ms: 5000);
      await open2(t, n('11', 'dialogue_new_shadow'), n('11b', 'dialogue_new_lines'), DialogueScreen(dialogue: newEp), DialogueScreen, ms: 4000);
      await open(t, n('12', 'locked_dialogue'), LockedDialogue(dialogue: locked));
      // 이용권 화면은 앱에서처럼 아래에서 올라오는 시트로 연다
      PaywallScreen.show(nav(t).context);
      await wait(t, 4000);
      await shot(t, n('13', 'paywall_top'));
      // 시뮬레이터에는 상품이 없다 → 「스토어에 연결하지 못했어요 · 다시 시도 / 닫기」가 뜬 상태
      try {
        await t.drag(find.byType(PaywallScreen).first, const Offset(0, -330));
      } catch (_) {}
      await shot(t, n('13a', 'paywall_load_failed'));
      try {
        await t.drag(find.byType(PaywallScreen).first, const Offset(0, -600));
      } catch (_) {}
      await shot(t, n('13b', 'paywall_bottom'));
      nav(t).pop();
      await wait(t, 1200);
      if (full) {
        await open(t, n('14', 'alphabet'), const AlphabetScreen());
        // 알파벳 소리 상세 — 「한국어와 비교」 칸은 한국어 화면에서만
        showItSoundSheet(nav(t).context, sound: kItSoundGroups[2].sounds.first, color: const Color(0xFF5B8C2A));
        await wait(t, 2500);
        await shot(t, n('14b', 'alphabet_sound_detail'));
        try {
          await t.drag(find.byType(ItSoundSheet).first, const Offset(0, -420));
        } catch (_) {}
        await shot(t, n('14c', 'alphabet_sound_detail_bottom'));
        nav(t).pop();
        await wait(t, 1200);
        await open(t, n('15', 'sense_course'), const SenseCourseScreen(), ms: 3500);
        await open(t, n('16', 'sense_lesson1'), const SenseLessonScreen(index: 0), ms: 4000);
        await open(t, n('17', 'grammar_hub'), const GrammarHubScreen());
        await open(t, n('18', 'curriculum'), const CurriculumScreen(), ms: 3500);
        await open(t, n('19', 'speaking_practice'), const SpeakingPracticeScreen());
        await open(t, n('20', 'chunk_search'), const ChunkSearchScreen());
        await open(t, n('21', 'custom_dialogue'), const CustomScriptScreen());
        await open(t, n('22', 'about'), const AboutScreen());
        await open(t, n('23', 'ui_lang_select'), const UiLangSelectScreen());
        await open(t, n('24', 'login'), const LoginScreen());
      }
    }

    // 첫 실행 — 화면 언어를 아직 안 골랐을 때
    UiLang.chosen = false;
    await t.pumpWidget(const ItalianUniverseApp(syncFirst: false));
    await wait(t, 3000);
    await shot(t, '00_first_run_ko');
    UiLang.chosen = true;

    await run('ko', full: true);
    await UiLang.set('en');
    await run('en', full: true);
    await UiLang.set('ko');
  });
}
