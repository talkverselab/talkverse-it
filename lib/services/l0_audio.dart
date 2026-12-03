import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:http/http.dart' as http;

import 'audio_service.dart';
import 'tts_service.dart';

/// 한 문장짜리 자료(「자주 쓰는 문장」·언어감각 예문·문법 강의 예문)의 녹음 — 서버 음성 목록(`/art/it/audio/manifest`)에서
/// 편 id 가 `l0_`·`sense_`·`gram_` 으로 시작하는 줄을 문장 글자로 찾는다(베트남어앱 방식).
/// 녹음이 있으면 녹음, 없거나 실패하면 기기 TTS. 서버에 음성이 올라오면 새 빌드 없이 저절로 쓴다.
class L0Audio {
  L0Audio._();
  static const manifestUrl = 'https://auth.talkverse.uk/art/it/audio/manifest';
  static Map<String, String>? _byText;
  static Future<void>? _loading;
  static final AudioPlayer _player = AudioPlayer();
  static final _phrase = RegExp(r'^(l0|sense|gram)_');

  static String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

  /// 목록(JSON) → 문장 글자(정규화) → 음성 주소. 여성 판을 먼저 쓴다(L0 는 한 목소리).
  static Map<String, String> index(String raw) {
    final j = json.decode(raw) as Map<String, dynamic>;
    final base = j['base'] as String? ?? 'https://auth.talkverse.uk/art/';
    final out = <String, String>{};
    for (final x in (j['items'] as List? ?? const [])) {
      if (x is! Map || !_phrase.hasMatch('${x['episode']}') || x['key'] == null || x['text'] == null) continue;
      final k = norm('${x['text']}');
      if (!out.containsKey(k) || x['voice'] == 'f') out[k] = '$base${x['key']}';
    }
    return out;
  }

  /// 화면을 열 때 한 번 받아 둔다(실패하면 빈 목록 — 다음에 화면을 열 때 다시 받는다).
  static Future<void> ensureLoaded() => _loading ??= () async {
        try {
          final r = await http.get(Uri.parse(manifestUrl)).timeout(const Duration(seconds: 8));
          if (r.statusCode == 200) _byText = index(utf8.decode(r.bodyBytes));
        } catch (_) {}
        if (_byText == null || _byText!.isEmpty) _loading = null;
      }();

  static String? urlOf(String text) => _byText?[norm(text)];

  static Future<void> speak(String text) async {
    if (_byText == null) ensureLoaded().ignore(); // 첫 누름은 기기 음성, 목록이 오면 다음부터 녹음
    final url = urlOf(text);
    if (url != null) {
      try {
        await AudioService.instance.ensureLoaded(); // iOS 재생 카테고리
        await TtsService.instance.stop();
        await _player.stop();
        await _player.play(UrlSource(url));
        return;
      } catch (_) {}
    }
    await TtsService.instance.speak(text);
  }

  static Future<void> stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    await TtsService.instance.stop();
  }
}
