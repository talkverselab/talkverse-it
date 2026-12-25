import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/ui_lang.dart';
import 'package:italian_universe/data/db/seed_loader.dart';
import 'package:italian_universe/embed.dart';
import 'package:italian_universe/screens/sync_screen.dart';
import 'package:italian_universe/screens/ui_lang_select_screen.dart';
import 'package:italian_universe/services/script_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 서버 확인이 끝나지 않아도 첫 화면은 바로 그려지고, 끝나거나 기다림 한도가 지나면 다음으로 넘어간다(12-25).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncScreen.passed = false;
    UiLang.chosen = false;
    UiLang.code = 'ko';
  });

  testWidgets('시작 일이 끝나기 전에는 시작 화면, 끝나면 언어 고르기', (t) async {
    final st = ValueNotifier<bool?>(null);
    await t.pumpWidget(ItalianUniverseApp(startup: st));
    expect(find.text('Italiano'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(UiLangSelectScreen), findsNothing);
    st.value = false;
    await t.pump();
    expect(find.byType(StartingScreen), findsNothing);
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
  });

  testWidgets('받을 그림이 있으면 시작 화면 다음에 내려받기', (t) async {
    final st = ValueNotifier<bool?>(null);
    await t.pumpWidget(ItalianUniverseApp(startup: st));
    st.value = true;
    await t.pump();
    expect(find.byType(SyncScreen), findsOneWidget);
  });

  // 통합 앱: embedInit()(standalone 아님) → embedApp(). 에셋은 packages/italian_universe/ 아래에서 읽힌다.
  testWidgets('통합 앱에서도 서버가 답하지 않는 동안 embedInit 이 끝나고, 한도 뒤에 넘어간다', (t) async {
    final dir = Directory.systemTemp.createTempSync('startup_gate');
    final saved = ScriptSync.instance;
    final m = t.binding.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    m.setMockMethodCallHandler(paths, (_) async => dir.path);
    const pre = 'packages/italian_universe/';
    final asked = <String>[];
    m.setMockMessageHandler('flutter/assets', (msg) async {
      final key = Uri.decodeFull(utf8.decode(msg!.buffer.asUint8List(msg.offsetInBytes, msg.lengthInBytes)));
      asked.add(key);
      final f = File('build/unit_test_assets/${key.startsWith(pre) ? key.substring(pre.length) : key}');
      return f.existsSync() ? ByteData.sublistView(f.readAsBytesSync()) : null;
    });
    addTearDown(() {
      ScriptSync.instance = saved;
      m.setMockMethodCallHandler(paths, null);
      m.setMockMessageHandler('flutter/assets', null);
      embedded = false;
      dir.deleteSync(recursive: true);
    });
    final never = Completer<String?>();
    ScriptSync.instance = ScriptSync.forTest(dir: Directory('${dir.path}/script'), fetch: (_) => never.future, baseline: {'rev': 1, 'files': {}});

    await t.runAsync(() async {
      final sw = Stopwatch()..start();
      await embedInit();
      expect(sw.elapsed, lessThan(ScriptSync.startupWait)); // 서버를 기다리지 않는다
    });
    expect(embedded, isTrue);
    await t.pumpWidget(embedApp());
    expect(find.byType(StartingScreen), findsOneWidget);

    await t.runAsync(() => Future<void>.delayed(ScriptSync.startupWait + const Duration(seconds: 2)));
    await t.pump();
    expect(find.byType(StartingScreen), findsNothing);
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
    // 기기 자료 채우기도 뒤에서 끝났다(다 채운 뒤에야 번호를 적는다)
    expect(asked, contains('${pre}assets/data/version.json'));
    await t.runAsync(() async {
      final bundled = await SeedLoader.bundledVersion();
      expect(bundled, greaterThan(0));
      expect((await SharedPreferences.getInstance()).getInt('it_db_version'), bundled);
    });
    await t.runAsync(appDb.close);
    await t.pumpWidget(const SizedBox());
  });

  test('서버 원고는 3초까지만 기다린다', () => expect(ScriptSync.startupWait, const Duration(seconds: 3)));
}
