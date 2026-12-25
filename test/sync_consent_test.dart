import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/embed_env.dart' as env;
import 'package:italian_universe/core/ui_lang.dart';
import 'package:italian_universe/screens/sync_screen.dart';
import 'package:italian_universe/services/content_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱의 서버 주소를 이 시험의 로컬 서버로 돌린다.
class _ToLocal extends HttpOverrides {
  final int port;
  _ToLocal(this.port);
  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client(super.createHttpClient(context), port);
}

class _Client implements HttpClient {
  final HttpClient real;
  final int port;
  _Client(this.real, this.port);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => real.getUrl(Uri(scheme: 'http', host: '127.0.0.1', port: port, path: url.path, query: url.hasQuery ? url.query : null));
  @override
  void close({bool force = false}) => real.close(force: force);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

/// 그림은 「지금 받기」를 누르기 전에는 받지 않고, 「나중에」는 정말 멈추며, 설정에서 이어 받는다(사용자 지시 2026-12-25). 통합 앱 방식(embedded)으로 돈다.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('묻기 전에는 안 받음 → 나중에 = 멈춤·다시 안 물음 → 설정에서 받다 멈추고 이어 받기', (t) async {
    env.embedded = true;
    addTearDown(() => env.embedded = false);
    final dir = Directory.systemTemp.createTempSync('it_consent');
    addTearDown(() => dir.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);

    const total = 40;
    var images = 0;
    var gate = Completer<void>();
    final server = (await t.runAsync(() => HttpServer.bind('127.0.0.1', 0)))!;
    await t.runAsync(() async => server.listen((r) async {
      if (r.uri.path.endsWith('/scene/manifest')) {
        r.response.write('{"items":[]}');
      } else if (r.uri.path.endsWith('/manifest')) {
        r.response.write(json.encode({'items': [for (var i = 0; i < total; i++) {'key_512': 'words/$i.jpg?v=a'}]}));
      } else {
        images++;
        await gate.future;
        r.response.write('x');
      }
      await r.response.close();
    }));
    addTearDown(() => t.runAsync(() => server.close(force: true)));
    final old = HttpOverrides.current;
    HttpOverrides.global = _ToLocal(server.port);
    addTearDown(() => HttpOverrides.global = old);
    Future<void> settle([int ms = 300]) async {
      await t.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    // 기계가 바쁘면 고정 시간으로는 모자란다 — 될 때까지(최대 20초) 기다린다
    Future<void> until(bool Function() ok) async {
      for (var i = 0; i < 200 && !ok(); i++) {
        await settle(100);
      }
      expect(ok(), isTrue);
    }

    final sync = ContentSync.instance;
    expect(await t.runAsync(sync.init), isTrue); // 처음 = 물어야 한다
    await t.pumpWidget(const MaterialApp(home: SyncScreen(next: Text('HOME'))));
    await settle();
    expect(find.text('그림 40장 · 약 1MB'), findsOneWidget);
    expect(images, 0, reason: '누르기 전에는 받지 않는다');

    await t.runAsync(() => t.tap(find.text('나중에 — 그림은 볼 때마다 받기')));
    await settle();
    expect(find.text('HOME'), findsOneWidget);
    expect(images, 0);
    expect(await t.runAsync(sync.init), isFalse, reason: '같은 그림이면 다시 묻지 않는다');

    // 설정에서 열어 받다가 그만두면 멈춘다
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(key: UniqueKey(), navigatorKey: nav, home: const Text('SET')));
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const SyncScreen())));
    await settle();
    await t.runAsync(() => t.tap(find.text('지금 받기')));
    await until(() => images == 6); // 한 번에 여섯 장
    await t.runAsync(() => t.tap(find.text('멈추기')));
    await settle();
    expect(find.text('지금 받기'), findsOneWidget);
    await t.runAsync(() => t.tap(find.text('닫기')));
    await settle();
    gate.complete();
    await until(() => !sync.progress.value.running);
    await settle();
    expect(find.text('SET'), findsOneWidget);
    expect(images, 6, reason: '그만두면 더 받지 않는다');
    expect(sync.missing, total - 6);

    // 이어 받으면 나머지만 받는다. 멈춘 직후(앞 받기가 정리되기 전) 다시 눌러도 끝까지 받고 저절로 닫힌다
    gate = Completer<void>();
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const SyncScreen())));
    await settle();
    expect(find.textContaining('그림 34장'), findsOneWidget);
    await t.runAsync(() => t.tap(find.text('지금 받기')));
    await until(() => images == 12);
    await t.runAsync(() => t.tap(find.text('멈추기')));
    await t.pump();
    await t.runAsync(() => t.tap(find.text('지금 받기')));
    await settle();
    gate.complete();
    await until(() {
      expect(find.textContaining('받지 못했습니다'), findsNothing); // 멈춘 앞 받기 때문에 잘못 뜨지 않는다
      return sync.missing == 0 && find.byType(SyncScreen).evaluate().isEmpty;
    });
    expect(images, total);
    expect(find.text('SET'), findsOneWidget);
    expect(find.byType(SyncScreen), findsNothing);
  });

  testWidgets('다 받았으면 받기 단추 대신 「모두 받았습니다」', (t) async {
    await t.pumpWidget(const MaterialApp(home: SyncScreen()));
    await t.pump();
    expect(find.text('그림을 모두 받았습니다.'), findsOneWidget);
    expect(find.text('지금 받기'), findsNothing);
  });

  testWidgets('작은 화면(320×568)·긴 언어에서도 넘치지 않는다', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final c in ['de', 'my', 'km', 'fr']) {
      UiLang.setForTest(c, UiLang.parse(File('assets/data/i18n/$c.json').readAsStringSync()));
      await t.pumpWidget(MaterialApp(key: ValueKey(c), home: const SyncScreen(next: Text('HOME'))));
      expect(t.takeException(), isNull, reason: c);
    }
    UiLang.setForTest('ko', const {});
  });

  test('내려받기 화면·설정 줄 문구는 화면 언어 20개에 모두 있다', () {
    final src = File('lib/screens/sync_screen.dart').readAsStringSync();
    const extra = ['남은 그림 {0}장 · 약 {1}MB', '탭하면 받을 그림을 확인합니다'];
    final keys = {...extra, for (final m in RegExp(r"trf?\('([^']+)'").allMatches(src)) m[1]!};
    expect(keys.length, greaterThan(12));
    final files = Directory('assets/data/i18n').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();
    expect(files.length, 20);
    for (final f in files) {
      final s = (json.decode(f.readAsStringSync()) as Map)['s'] as Map;
      expect([for (final k in keys) if (s[k] == null) k], isEmpty, reason: f.path);
    }
  });
}
