// 토크버스 필수 회화(12-14 uk) — 회화 목록 맨 위 묶음 줄과 「★ 필수」 뱃지 확인 컷.
// 실행: python3 tools/pane_shots.py <시뮬레이터 UDID> <출력폴더> integration_test/tv_series_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:italian_universe/core/l10n.dart';
import 'package:italian_universe/data/db/app_database.dart';
import 'package:italian_universe/data/db/seed_loader.dart';
import 'package:italian_universe/main.dart';
import 'package:italian_universe/screens/dialogue_screen.dart';
import 'package:italian_universe/services/dialogue_service.dart';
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

  testWidgets('tv series', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    appDb = AppDatabase();
    await SeedLoader(appDb).seedIfNeeded();
    await KoReadingPrefs.load();
    await UiLang.set('ko');
    await LearnerPrefs.load();
    await DialogueService.instance.ensureLoaded();
    await t.pumpWidget(const ItalianUniverseApp(syncFirst: false));
    await wait(t, 4000);
    nav(t).push(MaterialPageRoute(builder: (_) => const DialogueHomeScreen()));
    await wait(t, 3000);
    await shot(t, 't1_dialogue_home');
    nav(t).push(MaterialPageRoute(builder: (_) => const DialogueListScreen(region: '', island: '', series: '토크버스 필수 회화')));
    await wait(t, 2500);
    await shot(t, 't2_series_list');
  });
}
