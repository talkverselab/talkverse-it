import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/ui_lang.dart';
import 'package:italian_universe/embed.dart';
import 'package:italian_universe/screens/sync_screen.dart';
import 'package:italian_universe/screens/ui_lang_select_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 첫 실행 순서 = 그림 내려받기 → 화면 언어 → 홈(12-25 전 언어앱 공통).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SyncScreen.passed = false;
    UiLang.chosen = false;
    UiLang.code = 'ko';
  });

  testWidgets('내려받기가 먼저, 「나중에」를 누르면 언어 고르기', (t) async {
    await t.pumpWidget(const ItalianUniverseApp(syncFirst: true));
    await t.pump();
    expect(find.byType(SyncScreen), findsOneWidget);
    expect(find.byType(UiLangSelectScreen), findsNothing);
    await t.tap(find.byType(OutlinedButton));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
    // 앱 전체가 다시 그려져도(언어 바꾸기) 내려받기 화면으로 돌아가지 않는다
    UiLang.notifier.value++;
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SyncScreen), findsNothing);
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
  });

  testWidgets('받을 그림이 없으면 바로 언어 고르기', (t) async {
    await t.pumpWidget(const ItalianUniverseApp());
    await t.pump();
    expect(find.byType(UiLangSelectScreen), findsOneWidget);
  });
}
