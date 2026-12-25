import 'screens/ui_lang_select_screen.dart';
import 'services/dialogue_audio.dart';
import 'services/dialogue_service.dart';
import 'core/content_ready.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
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

/// 시작 일(낱말 채우기·서버 원고·그림 목록)의 결과 — null 이면 아직 하는 중(시작 화면), 끝나면 내려받기 화면을 띄울지.
final ValueNotifier<bool?> _startup = ValueNotifier(null);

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
  UiLang.contentTick.addListener(() => DialogueService.instance.ensureLoaded()); // 새 뜻풀이로 회화 목록을 다시 읽는다
  // 기다리지 않는다 — 시작 화면을 먼저 그리고, 시간이 걸리는 일은 뒤에서(12-25, 전에는 다 끝날 때까지 로고에 멈췄다)
  _startupWork().then((v) => _startup.value = v);
}

/// 시간이 걸리는 시작 일 셋을 함께 한다. 하나가 실패해도 앱은 열린다. 돌려주는 값 = 그림 내려받기 화면을 띄울지.
Future<bool> _startupWork() async {
  Future<void> seed() async {
    try {
      await SeedLoader(appDb).seedIfNeeded();
    } catch (e) {
      debugPrint('embedInit: $e');
    }
    ContentReady.check(); // 빈 메뉴 숨기기 — 낱말을 채운 뒤에 본다(기다리지 않음, 다 읽으면 메뉴가 다시 그려진다)
  }

  // 회화 원고는 켤 때마다 무조건 서버 판을 확인해 받는다 — 그림·음성 내려받기(선택·「나중에」)와 따로(일본어앱 빌드 114).
  // 느린 망에서는 startupWait 까지만 기다리고 앱을 연다(받기는 뒤에서 이어지고, 끝나면 번역 묶음과 회화 목록을 다시 읽는다).
  Future<void> script() async {
    try {
      await ScriptSync.instance.refresh().then((changed) async {
        if (changed) await UiLang.reload();
      }).timeout(ScriptSync.startupWait);
    } catch (_) {}
  }

  // 그림(장면 컷·단어 그림) 기기 내려받기: 버전이 다르면 로딩 화면에서 받고 시작(일본어앱 2026-11-04)
  Future<bool> art() async {
    try {
      final v = WidgetsBinding.instance.platformDispatcher.views.first;
      final wide = v.physicalSize.shortestSide / v.devicePixelRatio >= 600;
      return await ContentSync.instance.init(large: wide).timeout(const Duration(seconds: 10)); // 그림 목록도 10초까지만(외부 리뷰 12-13)
    } catch (_) {
      return false;
    }
  }

  final (_, _, syncFirst) = await (seed(), script(), art()).wait;
  return syncFirst;
}

/// runApp 에 넘기는 위젯(통합 앱은 이 언어 화면으로). [onSwitchLanguage] 가 있으면 프로필 · 설정에 「다른 언어 배우기」.
/// [onOrientation] = 단독 앱이 화면 방향을 다시 계산할 때(통합 앱은 넘기지 않는다).
Widget embedApp({VoidCallback? onSwitchLanguage, void Function(double shortest)? onOrientation}) {
  switchLanguage = onSwitchLanguage;
  return ItalianUniverseApp(startup: _startup, onOrientation: onOrientation);
}

class ItalianUniverseApp extends StatelessWidget {
  final bool syncFirst;

  /// 시작 일의 결과(null = 하는 중 → 시작 화면). 없으면 [syncFirst] 를 그대로 쓴다.
  final ValueListenable<bool?>? startup;
  final void Function(double shortest)? onOrientation;
  const ItalianUniverseApp({super.key, this.syncFirst = false, this.startup, this.onOrientation});

  static Widget _open(bool sync) => sync && !SyncScreen.passed ? const SyncScreen(next: FirstLang()) : const FirstLang();

  @override
  Widget build(BuildContext context) {
    // 표시 언어가 바뀌면 key 가 바뀌어 앱 전체가 새로 그려진다 (홈으로 돌아감).
    return ValueListenableBuilder<int>(
      valueListenable: UiLang.notifier,
      builder: (context, lang, _) => RedrawOn(
        signal: UiLang.contentTick, // 뜻풀이가 늦게 와도 보던 화면(내려받기·회화)은 그대로 두고 글자만
        child: MaterialApp(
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
        home: startup == null
            ? _open(syncFirst)
            : ValueListenableBuilder<bool?>(valueListenable: startup!, builder: (_, sync, _) => sync == null ? const StartingScreen() : _open(sync)),
        ),
      ),
    );
  }
}

/// [signal] 이 오르면 떠 있는 화면을 모두 다시 그린다. 상태·열린 화면은 그대로 둔다(일본어앱 78e33c0 과 같음, 2026-12-25).
class RedrawOn extends StatefulWidget {
  final Listenable signal;
  final Widget child;
  const RedrawOn({super.key, required this.signal, required this.child});
  @override
  State<RedrawOn> createState() => _RedrawOnState();
}

class _RedrawOnState extends State<RedrawOn> {
  @override
  void initState() {
    super.initState();
    widget.signal.addListener(_redraw);
  }

  @override
  void dispose() {
    widget.signal.removeListener(_redraw);
    super.dispose();
  }

  void _redraw() {
    if (!mounted) return;
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 시작 일을 하는 동안 바로 보이는 첫 화면 — 배우는 언어 이름과 도는 표시만.
class StartingScreen extends StatelessWidget {
  const StartingScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: AppColors.cal,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Italiano', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, color: AppColors.tinta)),
            SizedBox(height: 24),
            SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.italia)),
          ]),
        ),
      );
}

/// 처음 켰을 때 한 번 화면 언어를 고르게 하고 홈으로. 이미 고른 사람은 바로 홈.
class FirstLang extends StatelessWidget {
  const FirstLang({super.key});

  @override
  Widget build(BuildContext context) => UiLang.chosen ? const MainScreen() : UiLangSelectScreen(onDone: () {});
}
