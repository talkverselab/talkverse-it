import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;

import '../services/script_sync.dart';
import 'embed_env.dart';
import 'prefs.dart';

/// 화면 언어(설명 언어) — 출시 43개국에서 쓰는 말 가운데 고른다(사용자 지시 2026-12-03, 베트남어앱 방식).
/// 처음 켤 때 고르고 프로필에서 바꾼다. 원문은 한국어이고, 번역 묶음 `i18n/<코드>.json` 이
/// 「한국어 문구 → 그 언어 문구」 표다. 묶음은 서버 원고([ScriptSync])로도 받아 빌드 없이 고칠 수 있다.
/// 묶음에 없는 문구는 한국어 그대로 나온다. 이 앱이 가르치는 이탈리아어는 빼고 베트남어를 넣었다.
/// + 사용자 12-13 추가 8개(간체 중국어·러시아어·튀르키예어·폴란드어·헝가리어·그리스어·아랍어·페르시아어, 한국어앱과 같은 목록) = 29개.
class UiLang {
  UiLang._();

  /// (코드, 그 언어로 쓴 이름, 한국어 이름)
  static const langs = <(String, String, String)>[
    ('ko', '한국어', '한국어'),
    ('en', 'English', '영어'),
    ('ja', '日本語', '일본어'),
    ('zh-Hant', '繁體中文', '중국어 번체'),
    ('th', 'ไทย', '태국어'),
    ('id', 'Bahasa Indonesia', '인도네시아어'),
    ('ms', 'Bahasa Melayu', '말레이어'),
    ('fil', 'Filipino', '필리핀어'),
    ('my', 'မြန်မာ', '미얀마어'),
    ('km', 'ខ្មែរ', '크메르어'),
    ('lo', 'ລາວ', '라오어'),
    ('hi', 'हिन्दी', '힌디어'),
    ('uz', 'Oʻzbekcha', '우즈베크어'),
    ('kk', 'Қазақша', '카자흐어'),
    ('mn', 'Монгол', '몽골어'),
    ('es', 'Español', '스페인어'),
    ('pt', 'Português', '포르투갈어'),
    ('de', 'Deutsch', '독일어'),
    ('fr', 'Français', '프랑스어'),
    ('vi', 'Tiếng Việt', '베트남어'),
    ('nl', 'Nederlands', '네덜란드어'),
    ('zh-Hans', '简体中文', '중국어 간체'),
    ('ru', 'Русский', '러시아어'),
    ('tr', 'Türkçe', '튀르키예어'),
    ('pl', 'Polski', '폴란드어'),
    ('hu', 'Magyar', '헝가리어'),
    ('el', 'Ελληνικά', '그리스어'),
    ('ar', 'العربية', '아랍어'),
    ('fa', 'فارسی', '페르시아어'),
  ];

  /// 오른쪽에서 왼쪽으로 쓰는 말(아랍어·페르시아어) — 앱 틀(MaterialApp.builder)이 화면 전체를 RTL 로 그린다.
  static bool isRtl(String c) => c == 'ar' || c == 'fa';
  static bool get rtl => isRtl(code);

  static String code = 'ko';
  static bool chosen = false;

  /// 고를 때마다 오른다 — 앱 전체를 다시 그린다(embed.dart 가 듣는다). 같은 언어를 다시 골라도 오른다.
  static final ValueNotifier<int> notifier = ValueNotifier<int>(0);

  static const _key = 'ui_lang', _oldKey = 'app_lang'; // 옛 키 = 한국어·영어·일본어·중국어 네 가지를 돌려 가며 고르던 때
  static Map<String, String> _s = const {};

  /// 학습 자료 뜻풀이(회화 뜻·문법 설명·문장 뜻) 번역 — 언어마다 크므로 고른 언어 것만 서버에서 받아 기기에 둔다.
  static Map<String, String> _c = const {};
  static int _contentRev = 0;

  /// 읽어 둔 학습 자료가 지금 화면 언어·뜻풀이 묶음에 맞는지 견주는 표시 — 바뀌면 자료를 다시 읽는다.
  static String get stamp => '$code:$_contentRev';
  static final _hangul = RegExp('[가-힣]');

  static String nameOf(String c) => langs.firstWhere((l) => l.$1 == c, orElse: () => langs.first).$2;

  static Future<void> init() async {
    final p = await Prefs.getInstance();
    var c = p.getString(_key);
    if (c == null) {
      final old = p.getString(_oldKey); // 옛 설정을 잇는다(옛 「中文」은 간체였다 → 간체, 12-13 간체가 생김)
      if (old != null) c = old == 'zh' ? 'zh-Hans' : old;
    }
    if (c == 'zh') c = 'zh-Hans'; // 옛 간체 값 → 간체
    chosen = c != null;
    if (c != null && langs.any((l) => l.$1 == c)) {
      code = c;
      await _load();
    }
    notifier.value++;
  }

  /// 기기 언어에서 짐작한 첫 제안.
  static String guess() {
    final loc = PlatformDispatcher.instance.locale;
    final l = loc.languageCode;
    // 중국어: 간체(글자 표시 Hans, 또는 본토·싱가포르·말레이시아) / 번체(대만·홍콩·마카오)
    if (l == 'zh') {
      return (loc.scriptCode == 'Hans' || (loc.scriptCode == null && const {'CN', 'SG', 'MY'}.contains(loc.countryCode))) ? 'zh-Hans' : 'zh-Hant';
    }
    if (l == 'tl') return 'fil';
    return langs.any((x) => x.$1 == l) ? l : 'en';
  }

  static Future<void> set(String c) async {
    code = c;
    chosen = true;
    await (await Prefs.getInstance()).setString(_key, c);
    await _load(wait: true);
    notifier.value++;
  }

  /// 서버 원고가 바뀐 뒤 묶음을 다시 읽는다.
  static Future<void> reload() => _load();

  static Future<void> _load({bool fetch = true, bool wait = false}) async {
    _s = const {};
    _c = const {};
    _contentRev++;
    if (code == 'ko') return;
    try {
      _s = parse(await ScriptSync.instance.load('i18n/$code.json'));
    } catch (_) {/* 묶음이 없으면 한국어 그대로 */}
    try {
      var f = await _contentFile(code);
      if (!f.existsSync()) f = await _contentFile('en'); // 전에 대신 받아 둔 영어
      if (f.existsSync()) _c = Map<String, String>.from(json.decode(await f.readAsString()) as Map);
    } catch (_) {}
    if (!fetch) return;
    // 방금 고른 언어의 뜻풀이가 기기에 아직 없으면 받고 나서 넘어간다(안 그러면 첫 화면이 한국어로 남는다)
    if (wait && _c.isEmpty) {
      await _fetchContent(code);
    } else {
      _fetchContent(code).ignore();
    }
  }

  /// 뜻풀이 묶음 자리 = 서버 `script/it/i18n_content/<코드>.json` {한국어: 번역}. 서버 파일이 바뀌면(ETag) 다시 받아 다음 화면부터 쓴다.
  static Future<File> _contentFile(String c) async => File('${await dataDir()}/i18n_content_$c.json');

  static Future<void> _fetchContent(String c) async {
    try {
      final p = await Prefs.getInstance();
      final tagKey = 'i18n_content_etag_$c';
      final f = await _contentFile(c);
      final r = await http.get(
        Uri.parse('${ScriptSync.root}/i18n_content/$c.json'),
        headers: {if (f.existsSync() && p.getString(tagKey) != null) 'If-None-Match': p.getString(tagKey)!},
      ).timeout(const Duration(seconds: 40));
      if (r.statusCode != 200) {
        // 이 언어 뜻풀이가 아직 없으면 영어 묶음을 대신 쓴다(없는 것보다 낫다 — 그 언어 것이 올라오면 바뀐다)
        if (c == code && c != 'en' && _c.isEmpty) {
          await _fetchContent('en');
          final en = await _contentFile('en');
          if (c == code && en.existsSync()) {
            _c = Map<String, String>.from(json.decode(await en.readAsString()) as Map);
            _contentRev++;
            notifier.value++;
          }
        }
        return;
      }
      json.decode(utf8.decode(r.bodyBytes)); // 깨진 것은 쓰지 않는다
      await f.parent.create(recursive: true);
      await f.writeAsBytes(r.bodyBytes, flush: true);
      final tag = r.headers['etag'];
      if (tag != null) await p.setString(tagKey, tag);
      if (c == code) {
        await _load(fetch: false);
        notifier.value++;
      }
    } catch (_) {/* 없거나 끊기면 다음에 */}
  }

  /// 읽은 학습 자료(JSON)의 한국어 뜻풀이를 화면 언어로 바꾼 사본 — 표에 있는 문장만 바뀐다(이탈리아어·독음·낱말 칩은 한글 문장이 아니라 그대로).
  static dynamic deep(dynamic o) {
    if (code == 'ko' || (_c.isEmpty && _s.isEmpty)) return o;
    if (o is String) return _hangul.hasMatch(o) ? (_c[o] ?? _s[o] ?? _led(o, _c, _s)) : o;
    if (o is List) return [for (final v in o) deep(v)];
    if (o is Map) return <String, dynamic>{for (final e in o.entries) '${e.key}': _keep.contains(e.key) ? e.value : deep(e.value)};
    return o;
  }

  static const _keep = {'rd', 'rd_f', 'lemmas', 'lemmas_f', 'id', 'it', 'it_f'};

  static Map<String, String> parse(String raw) => {
        for (final e in ((json.decode(raw) as Map<String, dynamic>)['s'] as Map<String, dynamic>? ?? const {}).entries)
          if (e.value is String && (e.value as String).isNotEmpty) e.key: e.value as String,
      };

  /// 테스트용: 묶음을 바꿔 끼움.
  @visibleForTesting
  static void setForTest(String c, Map<String, String> s, {Map<String, String> content = const {}}) {
    code = c;
    _s = s;
    _c = content;
    _contentRev++;
  }

  /// 한국어 문구를 고른 화면 언어로. 표에 없으면 그대로.
  static String tr(String ko) => code == 'ko' ? ko : (_s[ko] ?? _c[ko] ?? _led(ko, _s, _c));

  // 「💡 메모」「☕ 제목」처럼 앞에 그림 글자·기호가 붙은 문구 — 앞을 떼고 뒤만 찾아 옮긴다. 없으면 그대로.
  static final _lead = RegExp(r'^([^\p{L}\p{N}]+)(\p{L}[\s\S]*)$', unicode: true);
  static String _led(String ko, Map<String, String> a, Map<String, String> b) {
    final m = _lead.firstMatch(ko);
    if (m == null) return ko;
    final rest = a[m[2]!] ?? b[m[2]!];
    return rest == null ? ko : '${m[1]}$rest';
  }
}

/// 「A → B」 사이 화살표 — 오른쪽에서 왼쪽으로 쓰는 화면(아랍어·페르시아어)에서는 차례가 거꾸로 그려지므로 ←(12-13).
String get arrowFwd => UiLang.rtl ? '←' : '→';
