import 'ui_lang.dart';

export 'ui_lang.dart';

/// UI 문구 — 고른 화면 언어([UiLang]) 묶음에서 찾고, 없으면 한국어 그대로.
/// 화면 문구(메뉴·버튼·안내)가 바뀐다. 번역 묶음은 `assets/data/i18n/<코드>.json`(서버 원고로도 받음).
String tr(String ko) => UiLang.tr(ko);

/// 보간 문구 — 템플릿의 `{0}`, `{1}`… 자리에 값을 채운다.
/// 예) trf('{0}단계 · 문장당 {1}초', [stage, sec])
String trf(String template, List<Object?> args) {
  var s = UiLang.tr(template);
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  // 영어 화면: 「1 episodes」 → 「1 episode」(번역 원고는 복수 한 가지라 1 일 때만 고친다, 12-10 uk 영어 화면 확인)
  if (UiLang.code == 'en') s = s.replaceAllMapped(_enOne, (m) => '1 ${m[1]}');
  return s;
}

final _enOne = RegExp(r'(?<![\d.,/])\b1 (episode|session|day|item|sentence|word|question|line|card|lesson|pattern|example|level)s\b');
