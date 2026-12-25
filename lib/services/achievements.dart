import 'package:drift/drift.dart' show ComparableExpr;
import 'package:flutter/foundation.dart';

import '../core/cliff.dart';
import '../core/l10n.dart';
import '../core/prefs.dart';
import '../embed.dart';
import '../screens/l0_course_screen.dart';
import '../screens/sense_course_screen.dart';
import 'achievement_service.dart';
import 'dialogue_service.dart';
import 'it_phonetics.dart';

/// 한 갈래의 달성률 — 한 것 / 전체.
class AchArea {
  final String key, emoji, title, unit;
  final int done, total;
  const AchArea(this.key, this.emoji, this.title, this.done, this.total, this.unit);
  double get rate => total <= 0 ? 0 : (done / total).clamp(0, 1).toDouble();
  int get pct => (rate * 100).round();
  bool get complete => total > 0 && done >= total;
}

class AchBadge {
  final String id, emoji, title, how;
  final bool earned;
  const AchBadge(this.id, this.emoji, this.title, this.how, this.earned);
}

class AchSnapshot {
  final List<AchArea> areas;
  final List<AchBadge> badges;
  final int streak, studyDays;
  const AchSnapshot(this.areas, this.badges, this.streak, this.studyDays);
  int get earned => badges.where((b) => b.earned).length;

  /// 전체 달성률 — 갈래마다 같은 무게.
  int get overall => areas.isEmpty ? 0 : (areas.fold<double>(0, (s, a) => s + a.rate) / areas.length * 100).round();
}

/// 달성률과 배지(베트남어앱 12-03 「많은 부분에 달성률」「배지를 한 20개」를 이탈리아어앱 기록에 맞춰 옮김).
/// 기록은 저마다의 저장소(L0·회화 완주·말하기·언어감각)를 그대로 읽고,
/// 저장소가 없던 곳(알파벳과 발음·절벽 단어)은 여기 [mark] 로 적는다.
class Achieve {
  Achieve._();

  /// 기록이 바뀔 때마다 오른다 — 화면이 이걸 듣고 다시 그린다.
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static String _k(String area) => 'ach_$area';
  static const _kDays = 'ach_days';

  static Future<Set<String>> marks(String area) async => {...?(await Prefs.getInstance()).getStringList(_k(area))};

  static Future<void> mark(String area, String id) async {
    final p = await Prefs.getInstance();
    final s = {...?p.getStringList(_k(area))};
    if (s.add(id)) await p.setStringList(_k(area), s.toList());
    await touch();
  }

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 오늘 공부했음을 적는다 — 어떤 연습이든 한 번 하면 부른다.
  static Future<void> touch({DateTime? now}) async {
    final p = await Prefs.getInstance();
    final s = {...?p.getStringList(_kDays)};
    if (s.add(_day(now ?? DateTime.now()))) await p.setStringList(_kDays, s.toList());
    tick.value++;
  }

  /// 오늘(또는 어제)까지 이어진 날 수.
  static int streakOf(Set<String> days, DateTime now) {
    var d = DateTime(now.year, now.month, now.day);
    if (!days.contains(_day(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (days.contains(_day(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  static Future<T> _safe<T>(Future<T> Function() f, T fallback) async {
    try {
      return await f();
    } catch (_) {
      return fallback;
    }
  }

  static (String, Future<AchSnapshot>)? _cache;

  /// 같은 기록 상태에서는 한 번만 계산한다.
  static Future<AchSnapshot> cached() {
    final k = '${tick.value}:${AchievementService.instance.changes.value}:${UiLang.stamp}';
    if (_cache?.$1 == k) return _cache!.$2;
    final f = snapshot();
    _cache = (k, f);
    return f;
  }

  static Future<AchSnapshot> snapshot({DateTime? now}) async {
    final p = await Prefs.getInstance();

    // 알파벳과 발음 — 들어 본 소리
    final alphaAll = {for (final g in kItSoundGroups) for (final s in g.sounds) '${g.name}/${s.label}'};
    final alphaSeen = (await marks('alpha')).intersection(alphaAll);

    // 언어감각 — 끝낸 회차(외울 대화)
    final senseIds = await _safe(
        () async => [for (final lv in ((await SenseCourse.load())['levels'] as List).cast<Map<String, dynamic>>()) for (final ls in (lv['lessons'] as List).cast<Map<String, dynamic>>()) ls['id'] as String],
        const <String>[]);
    final senseDone = (await _safe(() => SenseCourse.done(), <String>{})).intersection(senseIds.toSet()).length;

    // L0 — 마친 날, 아는 문장
    final l0 = await _safe(() => L0Course.load(), const <List<L0Item>>[]);
    final l0Days = l0.isEmpty ? 16 : l0.length;
    final l0Done = (await L0Course.doneDays()).where((d) => d <= l0Days).length;
    final l0Known = (await L0Course.known()).length;

    // 회화 — 끝까지 들은 편(레벨별)
    await _safe(() => AchievementService.instance.load(), null);
    await _safe(() => DialogueService.instance.ensureLoaded(), null);
    final byLv = <String, List<bool>>{};
    for (final d in DialogueService.instance.all) {
      byLv.putIfAbsent(d.region, () => []).add(AchievementService.instance.isDone(d.id));
    }
    int dn(String lv) => byLv[lv]?.where((x) => x).length ?? 0;
    int tt(String lv) => byLv[lv]?.length ?? 0;
    final dlgDone = byLv.values.fold<int>(0, (s, l) => s + l.where((x) => x).length);
    final dlgAll = byLv.values.fold<int>(0, (s, l) => s + l.length);
    final firstLv = (byLv.keys.toList()..sort()).firstOrNull;

    // 문장 말하기 — 통과한 문장
    final spoken = p.getKeys().where((k) => k.startsWith('speak_best_') && (p.getInt(k) ?? 0) > 0).length;
    final speakAll = await _safe(() async => (await appDb.select(appDb.turns).get()).length, 0);

    // 절벽 단어 — 들어 본 낱말
    final cliffAll = await _safe(() async => (await (appDb.select(appDb.words)..where((w) => w.rank.isBetweenValues(1, kWordCap))).get()).length, 0);
    final cliffSeen = (await marks('cliff_word')).length.clamp(0, cliffAll == 0 ? 99999 : cliffAll).toInt();

    final days = {...?p.getStringList(_kDays)};
    final streak = streakOf(days, now ?? DateTime.now());

    final areas = [
      AchArea('alpha', '🔤', tr('알파벳과 발음'), alphaSeen.length, alphaAll.length, tr('소리')),
      AchArea('sense', '🧠', tr('언어감각 익히기'), senseDone, senseIds.length, tr('회')),
      AchArea('l0', '🗣️', tr('자주 쓰는 문장'), l0Done, l0Days, tr('묶음')),
      for (final lv in DialogueService.levels)
        if (tt(lv) > 0) AchArea('dlg_$lv', '💬', trf('회화 {0}', [tr(DialogueService.levelKo[lv] ?? lv).split(' · ').first]), dn(lv), tt(lv), tr('편')),
      if (speakAll > 0) AchArea('speak', '🎤', tr('문장 말하기'), spoken.clamp(0, speakAll).toInt(), speakAll, tr('문장')),
      if (cliffAll > 0) AchArea('cliff', '⛰️', tr('자주 쓰는 단어'), cliffSeen, cliffAll, tr('낱말')),
    ];
    bool has(String k) => areas.any((a) => a.key == k && a.complete);
    final vowels = {for (final s in kItSoundGroups.first.sounds) '${kItSoundGroups.first.name}/${s.label}'};
    final badges = [
      AchBadge('alpha1', '🔡', tr('모음 일곱 소리'), tr('알파벳과 발음에서 모음을 모두 듣기'), alphaSeen.containsAll(vowels)),
      AchBadge('alpha', '🔤', tr('소리 박사'), tr('알파벳과 발음을 모두 듣기'), has('alpha')),
      AchBadge('sense1', '🧠', tr('감각의 시작'), tr('언어감각 한 회 끝내기'), senseDone >= 1),
      AchBadge('sense5', '📖', tr('언어감각 다섯 회'), tr('언어감각 다섯 회 끝내기'), senseDone >= 5),
      AchBadge('sense', '🎓', tr('언어감각 완주'), tr('언어감각을 모두 끝내기'), has('sense')),
      AchBadge('l0d1', '🌱', tr('첫 묶음'), tr('자주 쓰는 문장 첫 묶음 마치기'), l0Done >= 1),
      AchBadge('l0half', '🌿', tr('자주 쓰는 문장 절반'), tr('자주 쓰는 문장 묶음을 절반 마치기'), l0Done * 2 >= l0Days),
      AchBadge('l0', '🌳', tr('자주 쓰는 문장 완주'), tr('자주 쓰는 문장을 끝까지 마치기'), has('l0')),
      AchBadge('l0k100', '💯', tr('문장 100개'), tr('아는 자주 쓰는 문장 100개'), l0Known >= 100),
      AchBadge('dlg1', '💬', tr('첫 회화'), tr('회화 한 편 끝까지 듣기'), dlgDone >= 1),
      AchBadge('dlg10', '🗨️', tr('회화 10편'), tr('회화 10편 끝까지 듣기'), dlgDone >= 10),
      AchBadge('dlg30', '📚', tr('회화 30편'), tr('회화 30편 끝까지 듣기'), dlgDone >= 30),
      AchBadge('dlgLv', '🥉', tr('첫 레벨 정복'), tr('첫 레벨 회화를 모두 듣기'), firstLv != null && has('dlg_$firstLv')),
      AchBadge('dlgAll', '🏆', tr('회화 정복'), tr('회화를 모두 듣기'), dlgAll > 0 && dlgDone >= dlgAll),
      AchBadge('speak1', '🎉', tr('첫 말하기'), tr('문장 말하기에서 한 문장 통과'), spoken >= 1),
      AchBadge('speak20', '🎤', tr('말하기 스무 문장'), tr('문장 말하기에서 20문장 통과'), spoken >= 20),
      AchBadge('cliff20', '🪨', tr('낱말 스무 개'), tr('자주 쓰는 단어 20개 들어 보기'), cliffSeen >= 20),
      AchBadge('cliff200', '⛰️', tr('낱말 200개'), tr('자주 쓰는 단어 200개 들어 보기'), cliffSeen >= 200),
      AchBadge('streak3', '🔥', tr('사흘 연속'), tr('사흘 이어서 공부하기'), streak >= 3),
      AchBadge('streak7', '☄️', tr('일주일 연속'), tr('이레 이어서 공부하기'), streak >= 7),
    ];
    return AchSnapshot(areas, badges, streak, days.length);
  }
}
