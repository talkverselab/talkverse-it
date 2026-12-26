import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import '../core/prefs.dart';

import 'content_sync.dart';
import 'learner_prefs.dart';

/// 단어 그림·장면 컷(talkverse.uk 공용 그림 저장소) — 일본어앱 art_service 를 옮김(2026-11-03).
///
/// talkverse.uk 세션이 Cloudflare 에 올린 공개 API(인증 없음):
/// - 목록 `GET https://auth.talkverse.uk/art/it/manifest?level=R1` (level 생략 = 전체)
///   → `{lang, level, count, base, items:[{id, rank, level, word, reading, ko, en, pos, key_1024, key_512}]}`
/// - 그림 = `base + key` (512·1024 webp, 1년 캐시). 이탈리아어 세트(2026-11-03 731장).
/// 매니페스트는 SharedPreferences 에 하루 캐시하고, 없으면 그림 없이 카드가 그대로 나온다(실패해도 화면은 멀쩡해야 한다).
class ArtService {
  ArtService._();
  static final ArtService instance = ArtService._();

  static const manifestUrl = 'https://auth.talkverse.uk/art/it/manifest';
  /// 회화 장면 컷(uk 세션 2026-11-02 개통): `GET …/art/it/scene/manifest?episode=<편id>` → items[{episode,cut,key_1168,key_584,w,h}], 그림 = base+key.
  /// 컷 번호는 1부터, 대사를 컷 수로 고르게 나눠 보인다([cutNo]). 그림에는 말풍선·글자가 없고 앱이 얹는다.
  static const sceneManifestUrl = 'https://auth.talkverse.uk/art/it/scene/manifest';
  final Map<String, Map<int, String>> _scene = {}; // 편id → {컷번호 → URL(584폭)}
  final Map<String, Future<void>> _sceneLoading = {};
  static const _prefKey = 'art_manifest_it_v1';
  static const _prefAt = 'art_manifest_it_at';
  static const _ttl = Duration(hours: 24);

  String _base = '';
  final Map<String, String> _byWord = {}; // word → key_512
    Future<void>? _loading;
  bool get isLoaded => _byWord.isNotEmpty;

  /// 단어(표제어)로 512px 그림 주소. 없으면 null. 순위로는 찾지 않는다 — 음식 그림과 순위 번호가 겹쳐 엉뚱한 그림이 붙는다(12-26).
  /// 나라·도시·명절은 단어장에서 대문자(`Roma`)이고 그림 목록에서는 소문자라 소문자로도 찾는다.
  Future<String?> urlFor(String word) async {
    await _ensure();
    final key = _byWord[word] ?? _byWord[word.toLowerCase()];
    if (key == null || _base.isEmpty) return null;
    return _base.endsWith('/') ? '$_base$key' : '$_base/$key';
  }

  /// 문장 안에 들어 있는 그림 단어(2자 이상) 중 가장 긴 것의 그림. 핵심 단어에 그림이 없을 때의 보조.
  /// 라틴 문자 — **낱말 단위로** 맞춘다(부분 문자열이면 `di` 가 `dove` 에, `si` 가 `sì` 에 걸린다).
  /// 이탈리아어 생략형(`l'amico`)은 아포스트로피에서 끊어 `amico` 로 본다.
  Future<MapEntry<String, String>?> urlInText(String text) async {
    await _ensure();
    if (_base.isEmpty || text.isEmpty) return null;
    final words = wordsOf(text);
    String? best;
    for (final w in _byWord.keys) {
      if (w.length < 2 || !words.contains(w.toLowerCase())) continue;
      if (best == null || w.length > best.length) best = w;
    }
    if (best == null) return null;
    final key = _byWord[best]!;
    return MapEntry(best, _base.endsWith('/') ? '$_base$key' : '$_base/$key');
  }

  /// 문장 → 소문자 낱말 집합(글자·숫자 밖의 문자에서 끊는다. 악센트 글자 à·è·ì·ò·ù 는 글자로 본다).
  static Set<String> wordsOf(String text) =>
      text.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty).toSet();

  /// 대사를 그 편의 컷 수로 고르게 나눈다(12-26 uk 공용 규칙): 줄 i(0부터)·전체 N줄·컷 C장 → 컷 `i*C ~/ N + 1`.
  /// C 는 가장 큰 컷 번호. 8줄·4컷은 두 줄에 한 컷이고, 줄이 더 많아도 그림이 대사를 앞서가지 않는다.
  static int cutNo(int turnNum, int total, int cuts) => ((turnNum - 1) * cuts ~/ total + 1).clamp(1, cuts);

  /// 그림이 앞부분만 있어 고르게 나누면 뜻이 어긋나는 편 — 두 줄에 한 컷을 지킨다(uk 12-26).
  /// r5_life_b1: 14줄인데 그림 4장이 1~8줄. 5~7번 컷이 들어오면 두 방식이 같아지니 그때 뺀다.
  static const twoLineEpisodes = {'r5_life_b1'};

  /// 컷 목록에서 이 줄의 그림. 빠진 컷은 가장 가까운 컷(같으면 앞 컷). 목록이 비면 null.
  static String? pickCut(Map<int, String> cuts, int turnNum, int total, {bool twoLines = false}) {
    if (cuts.isEmpty || total <= 0) return null;
    final keys = cuts.keys.toList()..sort();
    final n = cutNo(turnNum, twoLines ? keys.last * 2 : total, keys.last);
    return cuts[keys.reduce((a, b) => (a - n).abs() <= (b - n).abs() ? a : b)];
  }

  /// 편의 장면 컷 URL(줄 번호 1부터, `total` = 그 편의 줄 수). 없으면 null. 편당 한 번만 받아 둔다(실패해도 조용히 null).
  Future<String?> sceneCut(String episodeId, int turnNum, {required int total, bool large = false}) async {
    final twoLines = twoLineEpisodes.contains(episodeId);
    // 학습자가 여자로 설정돼 있으면 여자판 컷(편id + '_f', 일본어앱 2026-11-03)을 먼저 — 없으면 기본 컷
    if (LearnerPrefs.gender.value == 'female') {
      final f = pickCut(await _sceneCuts('${episodeId}_f', large: large), turnNum, total, twoLines: twoLines);
      if (f != null) return f;
    }
    return pickCut(await _sceneCuts(episodeId, large: large), turnNum, total, twoLines: twoLines);
  }

  Future<Map<int, String>> _sceneCuts(String episodeId, {bool large = false}) async {
    final key = '$episodeId${large ? ':L' : ''}';
    if (_scene.containsKey(key)) return _scene[key]!;
    // 시작 때 받아 둔 전체 장면 매니페스트(ContentSync) — 편마다 네트워크를 타지 않는다(2026-11-04)
    final idx = ContentSync.instance.sceneIndex[episodeId];
    if (idx != null && idx.isNotEmpty) {
      final b = ContentSync.instance.base;
      return _scene[key] = {for (final e in idx.entries) e.key: '$b/${e.value}'};
    }
    await (_sceneLoading[key] ??= () async {
      final out = <int, String>{};
      try {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        final req = await client.getUrl(Uri.parse('$sceneManifestUrl?episode=${Uri.encodeQueryComponent(episodeId)}'));
        req.headers.set(HttpHeaders.userAgentHeader, 'talkverse-it/0.1');
        final res = await req.close().timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final j = json.decode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
          final base = (j['base'] as String? ?? '').replaceAll(RegExp(r'/$'), '');
          for (final it in (j['items'] as List? ?? const [])) {
            final m = it as Map<String, dynamic>;
            final k = (large ? m['key_1168'] : m['key_584']) as String? ?? m['key_1168'] as String?;
            final cut = m['cut'];
            if (k != null && cut is int && base.isNotEmpty) out[cut] = '$base/$k';
          }
        }
        client.close();
      } catch (e) {
        debugPrint('ArtService: scene manifest 실패 $episodeId $e');
      }
      _scene[key] = out;
    }());
    return _scene[key] ?? const {};
  }

  /// 로드 없이 즉시 조회(이미 받아 둔 경우만).
  String? urlForSync(String word) {
    final key = _byWord[word] ?? _byWord[word.toLowerCase()];
    if (key == null || _base.isEmpty) return null;
    return _base.endsWith('/') ? '$_base$key' : '$_base/$key';
  }

  Future<void> _ensure() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await Prefs.getInstance();
    final at = prefs.getInt(_prefAt) ?? 0;
    final cached = prefs.getString(_prefKey);
    final fresh = DateTime.now().millisecondsSinceEpoch - at < _ttl.inMilliseconds;
    if (cached != null && fresh && _apply(cached)) return;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      final req = await client.getUrl(Uri.parse(manifestUrl));
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        if (_apply(body)) {
          await prefs.setString(_prefKey, body);
          await prefs.setInt(_prefAt, DateTime.now().millisecondsSinceEpoch);
          client.close();
          return;
        }
      }
      client.close();
    } catch (e) {
      debugPrint('ArtService: manifest 실패 $e');
    }
    if (cached != null) _apply(cached); // 오래된 캐시라도 쓴다
  }

  bool _apply(String body) {
    try {
      final j = json.decode(body) as Map<String, dynamic>;
      final base = j['base'] as String? ?? '';
      final items = j['items'] as List<dynamic>? ?? const [];
      if (base.isEmpty || items.isEmpty) return false;
      _base = base;
      _byWord.clear();
      for (final it in items) {
        final m = it as Map<String, dynamic>;
        final key = m['key_512'] as String? ?? m['key_1024'] as String?;
        if (key == null) continue;
        final w = m['word'] as String?;
        if (w != null && w.isNotEmpty) _byWord[w] = key;
      }
      return _byWord.isNotEmpty;
    } catch (e) {
      debugPrint('ArtService: manifest 파싱 실패 $e');
      return false;
    }
  }
}
