// 외부 리뷰 수정 확인(12-13 uk) — 영어 화면으로 「자주 쓰는 문장」 동네 지도와 결제창(닫기 단추·쉬운 혜택 줄)을 찍는다.
// 실행: python3 tools/pane_shots.py <시뮬레이터 UDID> <출력폴더> integration_test/review_check_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:italian_universe/core/l10n.dart';
import 'package:italian_universe/data/db/app_database.dart';
import 'package:italian_universe/data/db/seed_loader.dart';
import 'package:italian_universe/data/entitlement.dart';
import 'package:italian_universe/data/purchase.dart';
import 'package:italian_universe/main.dart';
import 'package:italian_universe/screens/l0_course_screen.dart';
import 'package:italian_universe/screens/paywall_screen.dart';
import 'package:italian_universe/services/achievement_service.dart';
import 'package:italian_universe/services/curriculum_service.dart';
import 'package:italian_universe/services/ko_reading.dart';
import 'package:italian_universe/services/learner_prefs.dart';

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

  testWidgets('review check', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await UiLang.set('en');
    await LearnerPrefs.load();
    await AchievementService.instance.load();
    Entitlement.premiumOverride = false;
    await Purchase.configure('it', const [Plan('lang_it_1m', 1)]);
    await CurriculumService.instance.ensureLoaded();
    await t.pumpWidget(const ItalianUniverseApp(syncFirst: false));
    await wait(t, 4000);
    await shot(t, 'r1_home');
    nav(t).push(MaterialPageRoute(builder: (_) => const L0CourseScreen()));
    await wait(t, 3500);
    await shot(t, 'r2_l0_map');
    nav(t).pop();
    await wait(t, 1200);
    PaywallScreen.show(nav(t).context);
    await wait(t, 3000);
    await shot(t, 'r3_paywall');
    nav(t).pop();
    await UiLang.set('ko');
  });
}
