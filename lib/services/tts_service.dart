import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import '../core/platform.dart';

/// flutter_tts 기반 — 시스템 it-IT voice 사용.
///
/// 화자별 음성: 기기에 남/여 es 보이스가 있으면 voice 전환,
/// 없으면 피치(남 0.72 / 여 1.12)로 구분한다.
class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();

  static const String locale = 'it-IT';

  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  String? _speaking;

  Map<String, String>? _maleVoice;
  Map<String, String>? _femaleVoice;
  bool _voicesScanned = false;

  Future<void> _ensureInit() async {
    if (_initialized) return;
    if (isIOS) {
      // 무음 스위치가 켜져 있어도 재생되게, 다른 앱 소리는 잠시 줄이게
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [
          IosTextToSpeechAudioCategoryOptions.duckOthers,
          IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
        ],
        IosTextToSpeechAudioMode.spokenAudio,
      );
    }
    await _tts.setLanguage(locale);
    await _tts.setSpeechRate(0.45);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    _tts.setCompletionHandler(() => _finish());
    _tts.setCancelHandler(() => _finish());
    _tts.setErrorHandler((msg) => _finish());
    _initialized = true;
  }

  /// es 보이스 중 이름에 male/female 힌트가 있는 것을 1회 스캔.
  Future<void> _scanVoices() async {
    if (_voicesScanned) return;
    _voicesScanned = true;
    try {
      final voices = await _tts.getVoices;
      if (voices is! List) return;
      for (final v in voices) {
        if (v is! Map) continue;
        final name = (v['name'] ?? '').toString();
        final vLocale = (v['locale'] ?? '').toString();
        if (!vLocale.toLowerCase().startsWith('it')) continue;
        final lower = name.toLowerCase();
        final voice = {'name': name, 'locale': vLocale};
        // 안드로이드는 이름에 male/female 이 들어 있고, iOS 는 gender 필드로 준다.
        final gender = (v['gender'] ?? '').toString().toLowerCase();
        final isFemale = gender == 'female' || lower.contains('female');
        final isMale = gender == 'male' ||
            (lower.contains('male') && !lower.contains('female'));
        if (_maleVoice == null && isMale) _maleVoice = voice;
        if (_femaleVoice == null && isFemale) _femaleVoice = voice;
      }
    } catch (_) {
      // 보이스 목록 실패 시 피치 폴백만 사용
    }
  }

  bool isSpeaking(String text) => _speaking == text;

  Future<void> speak(String text) => _speakWith(text, null, 1.0);

  /// 화자 성별에 맞춰 읽기. gender: 'male' | 'female'
  /// rate: 말 속도(기본 0.45) — 회화 리더의 속도 칩이 바꾼다.
  Future<void> speakAs(String text, {required String gender, double? rate}) async {
    await _scanVoices();
    final male = gender == 'male';
    final voice = male ? _maleVoice : _femaleVoice;
    final pitch = voice != null ? 1.0 : (male ? 0.72 : 1.12);
    await _speakWith(text, voice, pitch, rate: rate);
  }

  Future<void> _speakWith(
      String text, Map<String, String>? voice, double pitch, {double? rate}) async {
    await _ensureInit();
    await _tts.stop();
    await _tts.setSpeechRate(rate ?? 0.45);
    if (voice != null) {
      await _tts.setVoice(voice);
    } else {
      await _tts.setLanguage(locale);
    }
    await _tts.setPitch(pitch);
    _speaking = text;
    await _tts.speak(text);
  }

  Completer<void>? _done;
  void _finish() {
    _speaking = null;
    final c = _done;
    _done = null;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// 다 읽을 때까지 기다리는 speakAs(커리큘럼 전체 듣기, 2026-11-22). 끝 신호가 안 오면 글 길이로 잡은 시간 뒤 넘어간다.
  Future<void> speakAsWait(String text, {required String gender, double? rate}) async {
    final c = Completer<void>();
    await speakAs(text, gender: gender, rate: rate);
    _done = c;
    await c.future.timeout(Duration(milliseconds: 2500 + text.length * 120), onTimeout: () {});
  }

  /// 녹음 재생기도 함께 멈춘다([DialogueAudio] 가 건다) — 화면들은 지금처럼 이 stop 만 부르면 된다.
  static void Function()? alsoStop;

  Future<void> stop() async {
    alsoStop?.call();
    await _tts.stop();
    _finish();
  }
}
