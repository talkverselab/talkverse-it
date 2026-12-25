import 'package:csv/csv.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../core/embed_env.dart';
import '../core/ui_lang.dart';

/// 단어장 낱말의 뜻을 화면 언어로 — 고른 언어의 번역이 없으면 영어 뜻(낱말표 csv 의 `en` 칸)으로 보인다.
class WordGloss {
  WordGloss._();
  static Map<String, String> _en = const {};
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      final rows = const CsvToListConverter(eol: '\n', shouldParseNumbers: false).convert(await rootBundle.loadString(assetPath('assets/data/freq/lang_it_top.csv')));
      final at = rows.first.indexOf('en');
      if (at < 0) return;
      _en = {for (final r in rows.skip(1)) if (r.length > at) '${r[1]}': '${r[at]}'.trim()};
    } catch (_) {/* 없으면 한국어 뜻 그대로 */}
  }

  static String of(String word, String? ko) => UiLang.trWord(word, ko ?? '', _en[word]);
}
