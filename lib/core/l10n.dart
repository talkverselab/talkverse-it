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
  return s;
}
