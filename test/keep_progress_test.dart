import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/prefs.dart';
import 'package:italian_universe/data/db/app_database.dart';
import 'package:italian_universe/data/db/seed_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 자료 번호(db)가 올라 회화 턴을 다시 채워도 학습 기록은 같은 문장에 남는다(12-26).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('자료 번호가 바뀌어도 배운 문장·즐겨찾기·복습 횟수가 남고, 없어진 턴의 기록만 빠진다', () async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await SeedLoader(db).seedIfNeeded();
    final before = await db.select(db.turns).get();
    expect(before.length, greaterThan(5));
    final a = before[1], b = before.last;
    final at = DateTime(2026, 12, 1, 9);
    await db.into(db.userProgress).insert(UserProgressCompanion.insert(turnId: Value(a.id), learned: const Value(true), reviewCount: const Value(4), lastReviewed: Value(at)));
    await db.into(db.userProgress).insert(UserProgressCompanion.insert(turnId: Value(b.id), favorite: const Value(true)));
    final gone = await db.into(db.turns).insert(TurnsCompanion.insert(level: 'L1', episodeId: const Value('없어진 편'), num: 1, speaker: 'A', es: 'Ciao'));
    await db.into(db.userProgress).insert(UserProgressCompanion.insert(turnId: Value(gone), learned: const Value(true)));

    // 옛 번호 → 번들 번호가 올라간 것과 같다. 말하기 최고 단계는 빌드 60 까지 턴 id 로 적혀 있다.
    SharedPreferences.setMockInitialValues({'it_db_version': 0, 'it__migrated_v1': true, 'it_speak_best_${a.id}': 3, 'it_speak_best_999999': 2});
    await SeedLoader(db).seedIfNeeded();

    final after = {for (final t in await db.select(db.turns).get()) t.id: t};
    expect(after.length, before.length);
    expect({for (final t in after.values) SeedLoader.speakKey(t)}.length, after.length, reason: '(단계·편·턴 번호)가 겹치지 않는다');
    expect(after.containsKey(a.id), isFalse, reason: '턴 id 는 새로 매겨진다');
    final got = {for (final p in await db.select(db.userProgress).get()) (after[p.turnId]!.episodeId, after[p.turnId]!.num, after[p.turnId]!.es): p};
    expect(got.length, 2);
    final pa = got[(a.episodeId, a.num, a.es)]!, pb = got[(b.episodeId, b.num, b.es)]!;
    expect((pa.learned, pa.favorite, pa.reviewCount, pa.lastReviewed), (true, false, 4, at));
    expect((pb.learned, pb.favorite), (false, true));
    final prefs = await Prefs.getInstance();
    expect({for (final k in prefs.getKeys()) if (k.startsWith('speak_best_')) k: prefs.getInt(k)}, {SeedLoader.speakKey(a): 3});
  });
}
