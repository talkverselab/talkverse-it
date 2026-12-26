import 'package:csv/csv.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/ui_lang.dart';
import 'package:italian_universe/data/db/app_database.dart';
import 'package:italian_universe/data/db/seed_loader.dart';
import 'package:italian_universe/main.dart';
import 'package:italian_universe/screens/word_flashcard_screen.dart';
import 'package:italian_universe/screens/word_quiz_screen.dart';
import 'package:italian_universe/services/word_gloss.dart';
import 'package:italian_universe/services/word_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 단어장(12-26): 낱말표 모양 · 뜻의 화면 언어 · 낱말만 다시 채우기 · 단어 카드와 퀴즈.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 회화 턴은 두고 낱말만 채운다(저장된 db 번호 = 번들 번호)
  Future<void> seedWordsOnly() async {
    SharedPreferences.setMockInitialValues({'it_db_version': await SeedLoader.bundledVersion()});
    await SeedLoader(appDb).seedIfNeeded();
  }

  setUpAll(() async {
    appDb = AppDatabase.forTesting(NativeDatabase.memory());
    await seedWordsOnly();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UiLang.setForTest('ko', const {});
  });

  test('낱말표: 순위·낱말이 겹치지 않고, 뜻이 비지 않고, 뺄 낱말이 없다', () async {
    final rows = const CsvToListConverter(eol: '\n', shouldParseNumbers: false).convert(await rootBundle.loadString('assets/data/freq/lang_it_top.csv'));
    final body = rows.skip(1).toList();
    expect(body.length, greaterThan(2000));
    expect({for (final r in body) r[0]}.length, body.length);
    expect({for (final r in body) r[1]}.length, body.length);
    expect(body.where((r) => r.length != 10 || '${r[4]}'.trim().isEmpty || '${r[9]}'.trim().isEmpty), isEmpty);
    final words = {for (final r in body) '${r[1]}'};
    expect(words.intersection({'merda', 'idiota', 'cazzo', 'stronzo', 'puttana', 'giovanni', 'maria', 'puo', 'faccio', 'suicidio', 'impiccare', 'sessuale'}), isEmpty);
    expect(words.containsAll({'essere', 'casa', 'Roma', "po'", 'vacca', 'porco'}), isTrue);
  });

  test('뜻은 화면 언어 번역 → 없으면 영어, 한국어 화면은 그대로', () async {
    await WordGloss.load();
    expect(WordGloss.of('casa', '집'), '집');
    UiLang.setForTest('de', const {'집': '틀림'}, content: const {'casa\t집': 'Haus'});
    expect(WordGloss.of('casa', '집'), 'Haus');
    expect(WordGloss.of('luna', '달(하늘의)'), 'moon');
  });

  test('뜻이 하나라도 겹치면 퀴즈 보기로 같이 내지 않는다', () {
    expect(senses('찾다 · 구하다').intersection(senses('찾다')), {'찾다'});
    expect(senses('〜にする · 返す').intersection(senses('帰る、返す')), {'返す'});
    expect(senses('달(한 달)').intersection(senses('달(하늘의)')), isEmpty);
  });

  test('낱말 번호만 바뀌면 낱말만 다시 채우고 학습 기록은 남는다', () async {
    final turn = await appDb.into(appDb.turns).insert(TurnsCompanion.insert(level: 'L1', num: 1, speaker: 'A', es: 'Ciao'));
    await appDb.into(appDb.userProgress).insert(UserProgressCompanion.insert(turnId: Value(turn), learned: const Value(true)));
    await appDb.delete(appDb.words).go();
    await seedWordsOnly();
    expect((await appDb.select(appDb.words).get()).length, greaterThan(2000));
    expect((await appDb.select(appDb.userProgress).get()).length, 1);
    expect((await WordService.instance.byLemmas(['roma', 'casa', 'merda'])).keys, {'roma', 'casa'});
  });

  Future<void> settle(WidgetTester t, Finder f) async {
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 30));
    }
    expect(f, findsWidgets);
  }

  testWidgets('단어 카드와 퀴즈가 좁은 폰·아이패드 폭에서 넘치지 않고 끝까지 간다', (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // 시험 환경에는 읽어 주기(TTS)가 없다 — 부르면 됐다고만 답한다
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (c) async => c.method == 'getVoices' ? <Object>[] : 1);
    for (final size in const [Size(320, 640), Size(1024, 768)]) {
      t.view.physicalSize = size;
      await t.pumpWidget(const MaterialApp(home: WordFlashcardScreen()));
      await settle(t, find.text('외웠어요'));
      expect(find.text('L0'), findsOneWidget);
      expect(find.text('L3'), findsOneWidget);
      await t.tap(find.text('외웠어요'));
      await t.pump();
      expect(t.takeException(), isNull);

      await t.pumpWidget(const MaterialApp(home: WordFlashcardScreen(key: ValueKey('only'), only: {'casa', 'amico'})));
      await settle(t, find.text('1 / 2'));

      await t.pumpWidget(const MaterialApp(home: WordQuizScreen(seed: 3)));
      await settle(t, find.byKey(const ValueKey('wq-step-2')));
      await t.tap(find.byKey(const ValueKey('wq-step-2')));
      await settle(t, find.byKey(const ValueKey('wq-stem')));
      for (var i = 0; i < kWordQuizSize; i++) {
        expect(find.byKey(const ValueKey('wq-opt-3')), findsOneWidget);
        await t.ensureVisible(find.byKey(const ValueKey('wq-opt-0')));
        await t.tap(find.byKey(const ValueKey('wq-opt-0')));
        await t.pump();
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.byKey(const ValueKey('wq-next')));
        await t.tap(find.byKey(const ValueKey('wq-next')));
        await t.pump();
      }
      expect(find.byKey(const ValueKey('wq-again')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}
