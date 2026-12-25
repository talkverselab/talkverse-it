import 'package:flutter/foundation.dart' show visibleForTesting;

import '../embed.dart';
import '../screens/episode_screen.dart';
import '../screens/grammar_lesson_screen.dart';
import 'speak_match.dart';
import '../core/l10n.dart';
import '../core/ui_lang.dart';

/// 검색 대상 문장 — 회화 턴 + 문법 예문.
class IndexedSentence {
  final String tl; // 대상어
  final String rd; // 한글 독음
  final String ko; // 뜻(화면 언어)
  final String rawKo; // 한국어 원문 뜻 — 한글로 찾을 때 쓴다
  final String source; // '회화 · 제목' | '문법 · 강의'
  final String gender; // TTS 음성
  const IndexedSentence(this.tl, this.rd, this.ko, this.source, this.gender, {this.rawKo = ''});
}

/// 청크 = 단어 1개 또는 이어진 단어 2~3개. 검색어가 들어간 청크별로 문장을 모은다.
class ChunkHit {
  final String chunk;
  final List<IndexedSentence> sentences;
  const ChunkHit(this.chunk, this.sentences);
}

/// 전 문장 청크 역인덱스 (언어 중립 — 띄어쓰기 단위).
class ChunkIndexService {
  ChunkIndexService._();
  static final ChunkIndexService instance = ChunkIndexService._();

  final List<IndexedSentence> _all = [];
  final Map<String, Set<int>> _index = {}; // 정규화 청크 → 문장 번호
  final Map<String, Map<String, int>> _surface = {}; // 정규화 청크 → 원형 빈도
  String? _stamp; // 뜻을 읽어 둔 화면 언어 — 바뀌면 다시 만든다

  List<IndexedSentence> get all => _all;

  /// 시험용 — DB 없이 문장만 넣는다.
  @visibleForTesting
  void addForTest(IndexedSentence s) => _add(s);

  Future<void> ensureLoaded() async {
    final stamp = UiLang.stamp;
    if (_stamp == stamp) return;
    await EpisodeCatalog.instance.ensureLoaded();
    final titles = {
      for (final m in EpisodeCatalog.instance.all) '${m.level}/${m.id}': tr(m.title),
    };
    final turns = await appDb.select(appDb.turns).get();
    final lessons = await GrammarLesson.loadAll();
    if (_stamp == stamp) return; // 기다리는 사이 다른 쪽에서 다 만들었다
    _all.clear();
    _index.clear();
    _surface.clear();
    for (final t in turns) {
      _add(IndexedSentence(
        t.es,
        t.rd ?? '',
        tr(t.ko ?? ''),
        trf('회화 · {0}', [titles['${t.level}/${t.episodeId}'] ?? t.level]),
        EpisodeCatalog.instance.speaker(t.level, t.speaker).gender,
        rawKo: t.ko ?? '',
      ));
    }
    for (final l in lessons) {
      for (final p in l.patterns) {
        for (final ex in (p['examples'] as List? ?? const []).whereType<Map>()) {
          final tl = '${ex['tl'] ?? ''}';
          if (tl.isEmpty) continue;
          _add(IndexedSentence(tl, '${ex['rd'] ?? ''}', '${ex['ko'] ?? ''}',
              trf('문법 · {0}', [l.title]), 'female'));
        }
      }
    }
    _stamp = stamp;
  }

  static final _wordRe = RegExp(r"[\p{L}\p{M}\p{N}'’-]+", unicode: true);

  void _add(IndexedSentence s) {
    final idx = _all.length;
    _all.add(s);
    final raw = _wordRe.allMatches(s.tl).map((m) => m.group(0)!).toList();
    for (var n = 1; n <= 3; n++) {
      for (var i = 0; i + n <= raw.length; i++) {
        final surface = raw.sublist(i, i + n).join(' ');
        final key = _norm(surface);
        if (key.isEmpty) continue;
        _index.putIfAbsent(key, () => {}).add(idx);
        final sf = _surface.putIfAbsent(key, () => {});
        sf[surface] = (sf[surface] ?? 0) + 1;
      }
    }
  }

  static String _norm(String s) => SpeakMatch.words(s).join(' ');

  static bool _hasHangul(String s) => RegExp(r'[가-힣]').hasMatch(s);

  String _display(String key) {
    final sf = _surface[key];
    if (sf == null || sf.isEmpty) return key;
    return (sf.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }

  /// 자주 나오는 단어 (검색 전 추천 칩).
  List<String> topWords(int n) {
    // 소문자로 한 번도 안 나온 낱말(Minjun·Giulia 같은 사람 이름)은 칩에서 뺀다(12-08 uk 리뷰)
    bool proper(String key) {
      final sf = _surface[key];
      return sf != null && sf.isNotEmpty && sf.keys.every((w) => w.isNotEmpty && w[0] != w[0].toLowerCase());
    }
    final singles = _index.entries.where((e) => !e.key.contains(' ') && e.key.length > 1 && !proper(e.key)).toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    // 칩에는 소문자 꼴을 보인다 — 문장 첫머리라 대문자로 가장 많이 나온 낱말(Sono·Dove)도 소문자로
    String chip(String key) {
      final lower = (_surface[key]?.entries.where((x) => x.key.isNotEmpty && x.key[0] == x.key[0].toLowerCase()).toList() ?? [])
        ..sort((a, b) => b.value.compareTo(a.value));
      return lower.isEmpty ? _display(key) : lower.first.key;
    }
    return [for (final e in singles.take(n)) chip(e.key)];
  }

  List<ChunkHit> search(String query) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    // 한글 → 뜻·독음에서 찾는다.
    if (_hasHangul(q)) {
      final hits = [
        for (final s in _all)
          if (s.ko.contains(q) || s.rawKo.contains(q) || s.rd.contains(q)) s,
      ];
      return hits.isEmpty ? const [] : [ChunkHit(q, hits)];
    }
    // 다른 화면 언어 학습자는 자기 말로 적는다 → 화면에 보이는 뜻에서도 찾는다(12-26).
    final lq = q.toLowerCase();
    final inMeaning = [
      if (UiLang.code != 'ko' && (lq.length > 1 || lq.codeUnitAt(0) > 0x2E7F))
        for (final s in _all)
          if (s.ko.toLowerCase().contains(lq)) s,
    ];
    final meaning = [if (inMeaning.isNotEmpty) ChunkHit(q, inMeaning)];
    final nq = _norm(q);
    if (nq.isEmpty) return meaning;
    final keys = _index.keys.where((k) => k.contains(nq)).toList()
      ..sort((a, b) {
        final ea = a == nq ? 0 : (a.startsWith(nq) ? 1 : 2);
        final eb = b == nq ? 0 : (b.startsWith(nq) ? 1 : 2);
        if (ea != eb) return ea.compareTo(eb);
        final c = _index[b]!.length.compareTo(_index[a]!.length);
        return c != 0 ? c : a.length.compareTo(b.length);
      });
    final exact = _index.containsKey(nq); // 이탈리아어에 꼭 맞는 말이 있으면 그것이 먼저
    return [
      if (!exact) ...meaning,
      for (final k in keys.take(40))
        ChunkHit(_display(k), [for (final i in _index[k]!) _all[i]]),
      if (exact) ...meaning,
    ];
  }
}
