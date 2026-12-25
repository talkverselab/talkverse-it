import 'screens/ui_lang_select_screen.dart';
import 'services/dialogue_audio.dart';
import 'core/content_ready.dart';
import 'package:flutter/material.dart';

import 'core/embed_env.dart';
import 'core/platform.dart';
import 'core/l10n.dart';
import 'core/theme.dart';
import 'data/account.dart';
import 'data/db/app_database.dart';
import 'data/db/seed_loader.dart';
import 'data/purchase.dart';
import 'screens/main_screen.dart';
import 'screens/sync_screen.dart';
import 'services/achievement_service.dart';
import 'services/content_sync.dart';
import 'services/curriculum_service.dart';
import 'services/script_sync.dart';
import 'services/usage.dart';
import 'services/ko_reading.dart';
import 'services/learner_prefs.dart';

export 'core/embed_env.dart' show embedded;

/// 통합 앱(Talkverse) 연결점 — 2026-11-09 uk 설계(일본어앱 embed.dart 와 같은 구조).
/// 단독 앱 `main()` 도 이 두 함수를 쓴다: `await embedInit(standalone: true)` → `runApp(embedApp())`.
/// 통합 앱: `await embedInit()` → 이 언어 화면을 열 때 `embedApp(onSwitchLanguage: …)`.

late final AppDatabase appDb;
bool _inited = false;
bool _syncFirst = false;

/// 「다른 언어 배우기」 — 통합 앱이 넘긴 콜백(없으면 메뉴를 안 보인다).
VoidCallback? switchLanguage;

/// 초기화 전부(화면 방향·runApp 제외). 여러 번 불러도 한 번만 한다.
Future<void> embedInit({bool standalone = false}) async {
  if (_inited) return;
  _inited = true;
  embedded = !standalone;
  WidgetsFlutterBinding.ensureInitialized();
  appDb = AppDatabase();
  // 준비 단계는 하나가 실패해도 다음으로 — 시작 화면에서 멈추지 않게(외부 리뷰 12-13)
  Future<void> safe(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('embedInit: $e');
    }
  }
  await safe(() => SeedLoader(appDb).seedIfNeeded());
  ContentReady.check(); // 빈 메뉴 숨기기(기다리지 않음 — 다 읽으면 메뉴가 다시 그려진다)
  await safe(KoReadingPrefs.load);
  await safe(UiLang.init); // 화면 언어(번역 묶음은 앱 안 것 — 서버 판은 아래에서 받은 뒤 다시 읽는다)
  await safe(LearnerPrefs.load);
  await safe(AchievementService.instance.load);
  Account.load(); // 저장된 로그인 표시 + 뒤에서 토큰 갱신(기다리지 않음)
  Usage.init(); // 화면 열람 기록(기다리지 않음)
  DialogueAudio.ensureLoaded(); // 회화 녹음 목록(기다리지 않음 — 없으면 기기 음성)
  // 통합 앱이면 결제 스트림은 공용 결제가 넘겨준다(Purchase.onPurchaseUpdates).
  Purchase.ownStream = standalone;
  // 상품 ID = PAYWALL_SPEC §1. 가격은 스토어에서 받은 값만 보인다(코드에 원화 없음, 11-23).
  Purchase.configure('it', const [
    Plan('lang_it_1m', 1),
    Plan('lang_it_3m', 3),
    Plan('lang_it_1y', 12),
    Plan('lang_it_life', 0),
    Plan('all_1y', 12, bundle: true),
    Plan('all_life', 0, bundle: true),
  ]);
  CurriculumService.instance.ensureLoaded(); // 잠금 값(무료 단계·스텝)도 커리큘럼 JSON 에서 — 뒤에서 읽음
  // 회화 원고는 켤 때마다 무조건 서버 판을 확인해 받는다 — 그림·음성 내려받기(선택·「나중에」)와 따로(일본어앱 빌드 114).
  // 느린 망에서는 startupWait 까지만 기다리고 앱을 연다(받기는 뒤에서 이어지고, 끝나면 회화 목록을 다시 읽는다).
  try {
    if (await ScriptSync.instance.refresh().timeout(ScriptSync.startupWait)) await UiLang.reload();
  } catch (_) {}
  // 그림(장면 컷·단어 그림) 기기 내려받기: 버전이 다르면 로딩 화면에서 받고 시작(일본어앱 2026-11-04)
  final v = WidgetsBinding.instance.platformDispatcher.views.first;
  final wide = v.physicalSize.shortestSide / v.devicePixelRatio >= 600;
  try {
    _syncFirst = await ContentSync.instance.init(large: wide).timeout(const Duration(seconds: 10)); // 그림 목록도 10초까지만(외부 리뷰 12-13)
  } catch (_) {
    _syncFirst = false;
  }
}

/// runApp 에 넘기는 위젯(통합 앱은 이 언어 화면으로). [onSwitchLanguage] 가 있으면 프로필 · 설정에 「다른 언어 배우기」.
/// [onOrientation] = 단독 앱이 화면 방향을 다시 계산할 때(통합 앱은 넘기지 않는다).
Widget embedApp({VoidCallback? onSwitchLanguage, void Function(double shortest)? onOrientation}) {
  switchLanguage = onSwitchLanguage;
  return ItalianUniverseApp(syncFirst: _syncFirst, onOrientation: onOrientation);
}

class ItalianUniverseApp extends StatelessWidget {
  final bool syncFirst;
  final void Function(double shortest)? onOrientation;
  const ItalianUniverseApp({super.key, this.syncFirst = false, this.onOrientation});

  @override
  Widget build(BuildContext context) {
    // 표시 언어가 바뀌면 key 가 바뀌어 앱 전체가 새로 그려진다 (홈으로 돌아감).
    return ValueListenableBuilder<int>(
      valueListenable: UiLang.notifier,
      builder: (context, lang, _) => MaterialApp(
        key: ValueKey('${UiLang.code}:$lang'),
        title: tr('이탈리아어유니버스'),
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.light,
        // 아이폰 Dynamic Type·갤럭시 글자 크기 설정이 커도 타일이 깨지지 않게 1.2배까지만
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          if (onOrientation != null) WidgetsBinding.instance.addPostFrameCallback((_) => onOrientation!(mq.size.shortestSide));
          return MediaQuery(
            data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.2)),
            child: Builder(builder: (c) => avoidDisplayFeatures(c, child ?? const SizedBox.shrink())), // 듀오 좌우 시스템 여백·경첩 비키기(core/platform.dart, 외부 리뷰 12-13)
          );
        },
        // 첫 실행 순서 = 그림 내려받기 → 화면 언어 → 홈(전 언어앱 공통, 12-25). 언어를 고르면 앱이 그 언어로 다시 그려져 홈으로 간다.
        home: syncFirst && !SyncScreen.passed ? const SyncScreen(next: FirstLang()) : const FirstLang(),
      ),
    );
  }
}

/// 처음 켰을 때 한 번 화면 언어를 고르게 하고 홈으로. 이미 고른 사람은 바로 홈.
class FirstLang extends StatelessWidget {
  const FirstLang({super.key});

  @override
  Widget build(BuildContext context) => UiLang.chosen ? const MainScreen() : UiLangSelectScreen(onDone: () {});
}
