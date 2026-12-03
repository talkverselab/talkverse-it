import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'audio_service.dart';
import 'dialogue_service.dart';
import 'learner_prefs.dart';
import 'tts_service.dart';

/// 서버 음성 목록의 한 줄.
class AudioLine {
  final String url, text;
  final int ms;
  const AudioLine(this.url, this.text, this.ms);
}

/// 회화 턴의 녹음(mp4) — 서버 음성 목록(`/art/it/audio/manifest`)을 읽어 편·턴·판(m·f)으로 찾는다(베트남어앱 방식, 12-03).
/// 녹음이 있고 지금 대사와 글자가 같으면 녹음, 아니면 기기 TTS. 대사를 고치면 음성을 다시 올리고 목록만 갱신하면 된다(새 빌드 없이).
class DialogueAudio {
  DialogueAudio._();
  static final DialogueAudio instance = DialogueAudio._();
  static const manifestUrl = 'https://auth.talkverse.uk/art/it/audio/manifest';

  /// 편 → 턴 → 판('m'·'f') → 줄.
  static Map<String, Map<int, Map<String, AudioLine>>> _index = const {};
  static Future<void>? _loading;

  /// 테스트용: 목록을 바꿔 끼움.
  @visibleForTesting
  static void setIndexForTest(String raw) => _index = parse(raw);

  static Map<String, Map<int, Map<String, AudioLine>>> parse(String raw) {
    final j = json.decode(raw) as Map<String, dynamic>;
    final base = j['base'] as String? ?? 'https://auth.talkverse.uk/art/';
    final out = <String, Map<int, Map<String, AudioLine>>>{};
    for (final x in (j['items'] as List? ?? const [])) {
      if (x is! Map || x['key'] == null || x['episode'] == null || x['turn'] is! num) continue;
      ((out['${x['episode']}'] ??= {})[(x['turn'] as num).toInt()] ??= {})['${x['voice'] ?? 'm'}'] =
          AudioLine('$base${x['key']}', '${x['text'] ?? ''}', (x['ms'] as num?)?.toInt() ?? 0);
    }
    return out;
  }

  /// 앱을 켤 때 한 번 받아 둔다(실패하면 다음에 부를 때 다시).
  static Future<void> ensureLoaded() => _loading ??= () async {
        TtsService.alsoStop = instance._stopPlayer;
        try {
          final r = await http.get(Uri.parse(manifestUrl)).timeout(const Duration(seconds: 8));
          if (r.statusCode == 200) _index = parse(utf8.decode(r.bodyBytes));
        } catch (_) {}
        if (_index.isEmpty) _loading = null;
      }();

  /// 지금 학습자 성별 판의 줄(그 판이 없으면 다른 판).
  static AudioLine? line(String episode, int turn) {
    final v = _index[episode]?[turn];
    if (v == null) return null;
    return v[LearnerPrefs.isFemale ? 'f' : 'm'] ?? v['m'] ?? v['f'];
  }

  static String _n(String s) => s.toLowerCase().replaceAll(RegExp(r'\([^)]*\)'), '').replaceAll(RegExp(r'[^\p{L}\p{N}{}]+', unicode: true), '');

  /// 녹음 문장과 지금 대사가 같은지 — 대소문자·구두점·공백은 무시, 대사의 `{name}` 같은 자리는 녹음의 어떤 말과도 맞는다.
  static bool sameText(String rec, String script) {
    final parts = script.split(RegExp(r'\{[a-z_]+\}')).map(_n).toList();
    final r = _n(rec);
    if (parts.length == 1) return r == parts[0];
    if (!r.startsWith(parts.first) || !r.endsWith(parts.last)) return false;
    var at = parts.first.length;
    for (final p in parts.sublist(1, parts.length - 1)) {
      final i = r.indexOf(p, at);
      if (i < 0) return false;
      at = i + p.length;
    }
    return at <= r.length - parts.last.length;
  }

  AudioPlayer? _player;
  Completer<void>? _wait;
  int _gen = 0;

  /// 녹음을 끝까지 재생한다. 녹음이 없거나 대사가 달라졌거나 재생에 실패하면 false(부르는 쪽이 TTS 로 넘긴다).
  Future<bool> play(String episode, int turn, String script, {double rate = 1.0}) async {
    final l = line(episode, turn);
    if (l == null || (l.text.isNotEmpty && !sameText(l.text, script))) return false;
    final my = ++_gen;
    try {
      await AudioService.instance.ensureLoaded(); // iOS 재생 카테고리
      await TtsService.instance.stop();
      _gen = my; // 위 stop 이 _stopPlayer 를 불러 번호를 올린다
      final p = _player ??= AudioPlayer();
      await p.stop();
      final done = _wait = Completer<void>();
      final sub = p.onPlayerComplete.listen((_) {
        if (!done.isCompleted) done.complete();
      });
      try {
        await p.setPlaybackRate(rate);
        await p.play(UrlSource(l.url)).timeout(const Duration(seconds: 12));
        if (my != _gen) return true;
        await p.setPlaybackRate(rate); // 일부 기기는 재생을 시작한 뒤에야 속도가 먹는다
        await done.future.timeout(Duration(milliseconds: (l.ms / rate).round() + 6000), onTimeout: () {});
      } finally {
        await sub.cancel();
      }
      return true;
    } catch (e) {
      debugPrint('DialogueAudio: 재생 실패 $episode/$turn $e');
      return false;
    }
  }

  void _stopPlayer() {
    _gen++;
    final w = _wait;
    if (w != null && !w.isCompleted) w.complete();
    _player?.stop().catchError((_) {});
  }
}

/// 대사 한 줄 듣기: 녹음이 있으면 녹음(끝날 때까지 기다림), 없으면 기기 TTS.
/// [rate] 1.0 = 보통 빠르기(TTS 에는 0.45 를 곱해 넘긴다). [wait] TTS 도 다 읽을 때까지 기다릴지.
Future<void> speakTurn(Dialogue d, DialogueTurn t, {double rate = 1.0, bool wait = false}) async {
  if (await DialogueAudio.instance.play(d.id, t.num, t.tl, rate: rate)) return;
  final text = t.tl.replaceAll(RegExp(r'\([^)]*\)'), '').replaceAll(RegExp(r'\{[a-z_]+\}'), '');
  final g = d.voiceGender(t.speaker);
  if (wait) {
    await TtsService.instance.speakAsWait(text, gender: g, rate: rate * 0.45);
  } else {
    await TtsService.instance.speakAs(text, gender: g, rate: rate * 0.45);
  }
}
