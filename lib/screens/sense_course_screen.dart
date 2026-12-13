import '../services/l0_audio.dart';
import '../services/achievements.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../services/script_sync.dart';
import 'package:http/http.dart' as http;
import 'package:video_player/video_player.dart';

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/entitlement.dart';
import '../services/usage.dart';
import '../services/ko_reading.dart';

/// 화면 이름: 언어감각 급은 S1~S10(세션, 사용자 2026-11-29). 내부 id·영상 주소는 `L<n>` 그대로.
// 언어감각 이름은 S1~S10(S = Session, VI_STANDARD §2 · NOTICES 12-09 06:00). 이용권 문구도 같은 이름. 내부 id 는 L1~L10.
String senseLabel(String id) => id.replaceFirst(RegExp(r'^L'), 'S');

/// 언어감각 익히기 — 정규과정. 일본어앱(빌드 96~112)의 화면을 옮김(2026-11-18). L1~L10, 급마다 외울 대화 1회 + 참고.
/// 칸 = it(이탈리아어)·rd(한글 독음)·ko. 서버 원고 판이 있으면 그것([ScriptSync]).
/// 회차 = 문법 짧은 설명(points.tip) → 감 익히는 문장(points.sentences). 데이터 `assets/data/grammar/sense_course.json`.
/// 내용은 간단하게 시작해 차차 늘린다 — 회차를 늘리려면 JSON 에 lessons 만 더하면 된다.
const _kDoneKey = 'sense_course_done';
const _kAsset = 'assets/data/grammar/sense_course.json';

class SenseCourse {
  static Map<String, dynamic>? _cache;
  static String _cacheRev = '';

  /// 스텝(급) 목록·제목·순서·내용은 모두 이 파일에서 — 서버 원고가 있으면 그것([ScriptSync]). 화면은 틀만(2026-11-23 사용자 지시).
  /// 내용이 없는 스텝(회차 0개, 외울 대화에 문장 0줄)은 숨긴다 — 서버에 내용이 오면 저절로 나타남. 서버 판이 바뀌면 다시 읽는다.
  static Future<Map<String, dynamic>> load() async {
    final sync = ScriptSync.instance;
    await sync.init();
    if (_cache != null && _cacheRev == '${sync.shownRev}:${UiLang.stamp}') return _cache!;
    // loadString 은 큰 파일을 다른 isolate 에서 풀어 위젯 테스트가 멈춘다 — 바이트로 읽어 여기서 푼다.
    final d = UiLang.deep(json.decode(await sync.load(_kAsset.substring('assets/data/'.length)))) as Map<String, dynamic>;
    _cacheRev = '${sync.shownRev}:${UiLang.stamp}';
    return _cache = visible(d);
  }

  /// 빈 스텝·빈 회차를 뺀 사본.
  static Map<String, dynamic> visible(Map<String, dynamic> d) {
    bool hasContent(Map<String, dynamic> ls) =>
        ls['open'] != null || ls['kind'] != 'memorize' || ((ls['sentences'] as List?) ?? const []).isNotEmpty;
    final levels = <Map<String, dynamic>>[];
    for (final lv in ((d['levels'] as List?) ?? const []).cast<Map<String, dynamic>>()) {
      final lessons = ((lv['lessons'] as List?) ?? const []).cast<Map<String, dynamic>>().where(hasContent).toList();
      if (lessons.any((ls) => ls['kind'] == 'memorize' || ls['open'] != null)) levels.add({...lv, 'lessons': lessons});
    }
    return {...d, 'levels': levels};
  }

  static Future<Set<String>> done() async => ((await Prefs.getInstance()).getStringList(_kDoneKey) ?? const []).toSet();

  static Future<void> markDone(String id) async {
    final p = await Prefs.getInstance();
    final s = (p.getStringList(_kDoneKey) ?? <String>[]).toSet()..add(id);
    await p.setStringList(_kDoneKey, s.toList());
    await Achieve.touch();
  }

  /// 모든 회차를 순서대로 (레벨, 회차) 쌍으로.
  static List<(Map<String, dynamic>, Map<String, dynamic>)> flat(Map<String, dynamic> d) => [
        for (final lv in (d['levels'] as List).cast<Map<String, dynamic>>())
          for (final ls in (lv['lessons'] as List).cast<Map<String, dynamic>>()) (lv, ls),
      ];
}

class SenseCourseScreen extends StatefulWidget {
  const SenseCourseScreen({super.key});

  @override
  State<SenseCourseScreen> createState() => _SenseCourseScreenState();
}

class _SenseCourseScreenState extends State<SenseCourseScreen> {
  Map<String, dynamic>? _data;
  Set<String> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await SenseCourse.load();
    final done = await SenseCourse.done();
    if (!mounted) return;
    setState(() {
      _data = d;
      _done = done;
    });
  }

  /// 회차 index(전체 순서)가 몇 급인지(1부터).
  int _levelNo(int index) {
    final d = _data;
    if (d == null) return 1;
    var i = 0, lvNo = 0;
    for (final lv in (d['levels'] as List).cast<Map<String, dynamic>>()) {
      lvNo++;
      i += (lv['lessons'] as List).length;
      if (index < i) return lvNo;
    }
    return lvNo;
  }

  Future<void> _open(int index) async {
    // 2급부터는 이용권(PAYWALL_SPEC §2, 무료 급 수는 서버 freeSenseLevels)
    if (!await Entitlement.gate(context, Entitlement.senseLevelOpen(_levelNo(index))) || !mounted) return;
    await openFull(context, (_) => SenseLessonScreen(index: index));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text(tr('언어감각 익히기'))),
      body: d == null ? const Center(child: CircularProgressIndicator()) : _body(d),
    );
  }

  Widget _body(Map<String, dynamic> d) {
    final all = SenseCourse.flat(d);
    bool isRef(Map<String, dynamic> l) => l['kind'] == 'ref';
    final next = all.indexWhere((e) => !isRef(e.$2) && !_done.contains(e.$2['id']));
    final real = all.where((e) => !isRef(e.$2)).toList();
    final children = <Widget>[
      Text(tr('영상을 보고, 대화를 통째로 외워요. 규칙은 참고에만 있어요.'),
          style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
      const SizedBox(height: 4),
      Text(trf('{0}/{1}회 마침', [real.where((e) => _done.contains(e.$2['id'])).length, real.length]),
          style: const TextStyle(fontSize: 12, color: AppColors.muted)),
    ];
    var i = 0;
    for (final lv in (d['levels'] as List).cast<Map<String, dynamic>>()) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Text('${senseLabel(lv['id'] as String)}  ${lv['title']}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.sumi)),
      ));
      var n = 1;
      for (final ls in (lv['lessons'] as List).cast<Map<String, dynamic>>()) {
        final idx = i;
        final isDone = _done.contains(ls['id']);
        final isNext = idx == next;
        if (ls['open'] != null) {
          // 다른 메뉴로 가는 버튼(회차 아님)
          children.add(Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              key: ValueKey('sense-${ls['id']}'),
              style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ai, side: const BorderSide(color: AppColors.ai), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () => _open(idx),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(tr(ls['title'] as String), style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ));
          i++;
          continue;
        }
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: isNext ? AppColors.washiDeep : AppColors.washi,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: isNext ? AppColors.ai : AppColors.line, width: isNext ? 1.4 : 1),
            ),
            child: InkWell(
              key: ValueKey('sense-${ls['id']}'),
              borderRadius: BorderRadius.circular(12),
              onTap: () => _open(idx),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(children: [
                  // 영어 등에서는 「Session 1」「Reference」가 길다 — 좁은 칸에서 꺾이지 않게 글자를 줄여 한 줄로
                  SizedBox(
                    width: UiLang.code == 'ko' ? 44 : 72,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(isRef(ls) ? tr('참고') : trf('{0}회', [n]),
                          maxLines: 1, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.ai)),
                    ),
                  ),
                  Expanded(
                    child: Text(ls['title'] as String,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.sumi)),
                  ),
                  if (!Entitlement.senseLevelOpen(_levelNo(idx)))
                    const LockBadge(size: 18)
                  else if (isDone)
                    const Icon(Icons.check_circle, color: AppColors.matcha, size: 20)
                  else if (isNext)
                    Text(tr('다음'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ai)),
                ]),
              ),
            ),
          ),
        ));
        i++;
        if (!isRef(ls)) n++;
      }
    }
    return ListView(padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: children);
  }
}

/// 한 회차 — 문법 설명 → 문장. 아래 「마침 · 다음 회」 버튼.
class SenseLessonScreen extends StatefulWidget {
  final int index;
  const SenseLessonScreen({super.key, required this.index});

  @override
  State<SenseLessonScreen> createState() => _SenseLessonScreenState();
}

class _SenseLessonScreenState extends State<SenseLessonScreen> {
  List<(Map<String, dynamic>, Map<String, dynamic>)>? _all;

  @override
  void initState() {
    super.initState();
    SenseCourse.load().then((d) {
      if (!mounted) return;
      setState(() => _all = SenseCourse.flat(d));
      Usage.sense(_all![widget.index].$2['id'] as String);
    });
  }

  Future<void> _finish() async {
    final all = _all!;
    if (all[widget.index].$2['kind'] == 'ref') {
      Navigator.of(context).pop(); // 참고는 기록하지 않는다
      return;
    }
    await SenseCourse.markDone(all[widget.index].$2['id'] as String);
    if (!mounted) return;
    var nextIdx = widget.index + 1;
    while (nextIdx < all.length && all[nextIdx].$2['kind'] == 'ref') {
      nextIdx++;
    }
    final lvIds = all.map((e) => e.$1['id']).toSet().toList();
    if (nextIdx < all.length && !Entitlement.senseLevelOpen(lvIds.indexOf(all[nextIdx].$1['id']) + 1)) {
      // 다음 회가 잠긴 급이면 결제 화면 — 안 사면 목록으로
      await Entitlement.showPaywall(context);
      if (!mounted) return;
      if (!Entitlement.senseLevelOpen(lvIds.indexOf(all[nextIdx].$1['id']) + 1)) {
        Navigator.of(context).pop();
        return;
      }
    }
    if (nextIdx < all.length) {
      Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => SenseLessonScreen(index: nextIdx)));
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all == null) {
      return const Scaffold(backgroundColor: AppColors.washi, body: Center(child: CircularProgressIndicator()));
    }
    final (lv, ls) = all[widget.index];
    final lessons = (lv['lessons'] as List);
    final isRef = ls['kind'] == 'ref';
    final n = lessons.take(lessons.indexOf(ls) + 1).where((l) => (l as Map)['kind'] != 'ref').length;
    final points = ((ls['points'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final memorize = ls['kind'] == 'memorize';
    final last = !all.skip(widget.index + 1).any((e) => e.$2['kind'] != 'ref');
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text('${senseLabel(lv['id'] as String)} · ${isRef ? tr('참고') : trf('{0}회', [n])}  ${ls['title']}', overflow: TextOverflow.ellipsis),
        actions: const [KoReadingToggleAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        children: memorize ? [_Memorize(lesson: ls)] : [for (final p in points) _Point(point: p)],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottomInset(context)),
        child: FilledButton(
          key: const ValueKey('sense-finish'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.ai, minimumSize: const Size.fromHeight(48)),
          onPressed: _finish,
          child: Text(isRef ? tr('닫기') : (last ? tr('마침') : tr('마침 · 다음 회'))),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  final Map<String, dynamic> point;
  const _Point({required this.point});

  @override
  Widget build(BuildContext context) {
    final sentences = (point['sentences'] as List).cast<Map<String, dynamic>>();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppColors.washi,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
        boxShadow: kCardShadow,
      ),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(point['head'] as String,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.ai)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(8)),
          child: Text('💡 ${point['tip']}', style: const TextStyle(fontSize: 13, color: AppColors.sumi, height: 1.45)),
        ),
        const SizedBox(height: 6),
        for (final s in sentences)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s['it'] as String,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.35)),
                  if ((s['rd'] as String?)?.isNotEmpty ?? false)
                    KoReadingText(s['rd'] as String, style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
                  Text(s['ko'] as String,
                      style: const TextStyle(fontSize: 13, color: AppColors.ai, fontWeight: FontWeight.w600)),
                ]),
              ),
              IconButton(
                tooltip: tr('듣기'),
                icon: const Icon(Icons.volume_up, color: AppColors.beni, size: 22),
                onPressed: () => L0Audio.speak(plainMarked(s['it'] as String)),
              ),
            ]),
          ),
      ]),
    );
  }
}

/// 외울 대화 회차 — 영상 → 안내 한 줄 → 문장만(규칙 설명 없음).
/// 문장 표시 `{글자|번호}` = 그 급의 문법 자리. 같은 번호는 이탈리아어·한국어에서 같은 색 — 두 말을 견줘 보게.
const _kMarkColors = [
  Color(0xFFD83A3A), Color(0xFF2F6FDB), Color(0xFF1E9E5A), Color(0xFFE08A00), Color(0xFF8E44AD),
  Color(0xFF00897B), Color(0xFFC2185B), Color(0xFF5D4037), Color(0xFF3949AB), Color(0xFF7CB342),
];

final _kMark = RegExp(r'\{([^|}]+)\|(\d+)\}');

/// 표시 없앤 본문(듣기용).
String plainMarked(String s) => s.replaceAllMapped(_kMark, (m) => m.group(1)!);

List<InlineSpan> markedSpans(String s, TextStyle base) {
  final out = <InlineSpan>[];
  var i = 0;
  for (final m in _kMark.allMatches(s)) {
    if (m.start > i) out.add(TextSpan(text: s.substring(i, m.start)));
    final c = _kMarkColors[(int.parse(m.group(2)!) - 1) % _kMarkColors.length];
    out.add(TextSpan(
        text: m.group(1),
        style: TextStyle(color: c, fontWeight: FontWeight.w900, decoration: TextDecoration.underline, decorationColor: c.withValues(alpha: 0.5), decorationThickness: 2)));
    i = m.end;
  }
  if (i < s.length) out.add(TextSpan(text: s.substring(i)));
  return out;
}

class _Memorize extends StatelessWidget {
  final Map<String, dynamic> lesson;
  const _Memorize({required this.lesson});

  @override
  Widget build(BuildContext context) {
    final sentences = (lesson['sentences'] as List).cast<Map<String, dynamic>>();
    final video = (lesson['video'] as String?) ?? '';
    const tlStyle = TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.45);
    const koStyle = TextStyle(fontSize: 14, color: AppColors.sumi, height: 1.45);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // 영상 자리 = 원고의 video(서버 파일 이름 「sense_L3」 또는 전체 주소)가 먼저, 없으면 회차 id 에서(sense_L<급>.mp4).
      // 서버에 올리기만 하면 새 빌드 없이 보이고, 없으면 칸째 숨긴다(베트남어앱 방식, 12-03).
      ServerLessonVideo(key: ValueKey('sense-video-${lesson['id']}-$video'), lessonId: (lesson['id'] as String?) ?? '', video: video),
      // 영상은 한국어판뿐 — 다른 화면 언어에서는 그 사실을 한 줄로 알린다(영상이 없으면 이 줄도 없다)
      if (UiLang.code != 'ko' && ServerLessonVideo.urlFor((lesson['id'] as String?) ?? '', video) != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(tr('영상은 한국어로 나옵니다'), style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
        ),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(10)),
        child: Text('💡 ${lesson['note'] ?? ''}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.sumi, height: 1.45)),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < sentences.length; i++)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          decoration: BoxDecoration(color: AppColors.washi, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line), boxShadow: kCardShadow),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${i + 1}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.ai)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (sentences[i]['who'] != null) Text(sentences[i]['who'] as String, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.sumiLight)),
                Text.rich(TextSpan(style: tlStyle, children: markedSpans(sentences[i]['it'] as String, tlStyle))),
                if ((sentences[i]['rd'] as String?)?.isNotEmpty ?? false)
                  KoReadingText(sentences[i]['rd'] as String, style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight)),
                const SizedBox(height: 4),
                Text.rich(TextSpan(style: koStyle, children: markedSpans(sentences[i]['ko'] as String, koStyle))),
              ]),
            ),
            IconButton(
              tooltip: tr('듣기'),
              icon: const Icon(Icons.volume_up, color: AppColors.beni, size: 22),
              onPressed: () => L0Audio.speak(plainMarked(sentences[i]['it'] as String)),
            ),
          ]),
        ),
      if ((lesson['footnotes'] as List?)?.isNotEmpty ?? false) ...[
        const SizedBox(height: 16),
        Text(tr('한국어와 다른 곳만 잠깐'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.sumiLight)),
        const SizedBox(height: 4),
        for (final f in (lesson['footnotes'] as List).cast<String>())
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('· $f', style: const TextStyle(fontSize: 11.5, color: AppColors.sumiLight, height: 1.45)),
          ),
      ],
    ]);
  }
}

/// 서버의 정해진 자리(`video/it/sense_L<급>.mp4`)에 영상이 있으면 보여 준다 — 없으면 아무것도 안 그린다.
/// 재생 주소에 파일 지문을 붙여, 영상을 바꿔 올리면 옛 영상이 남지 않는다.
class ServerLessonVideo extends StatefulWidget {
  final String lessonId; // 'L3-talk'
  final String video; // 원고의 video — 서버 파일 이름 또는 전체 주소(비면 id 에서)
  const ServerLessonVideo({super.key, required this.lessonId, this.video = ''});

  static const root = 'https://auth.talkverse.uk/art/video/it/';

  /// 테스트용: 서버에 묻는 일을 바꿔 끼움(주소 → 응답 머리, 없으면 null).
  @visibleForTesting
  static Future<Map<String, String>?> Function(String url)? headOverride;

  static String? urlFor(String lessonId, [String video = '']) {
    if (video.startsWith('http')) return video;
    if (video.isNotEmpty) return '$root${video.endsWith('.mp4') ? video : '$video.mp4'}';
    final m = RegExp(r'^L(\d+)').firstMatch(lessonId);
    return m == null ? null : '${root}sense_L${m.group(1)}.mp4';
  }

  /// 재생 주소 — 파일 지문(etag, 없으면 크기)을 붙인다.
  static String stamped(String url, Map<String, String> headers) {
    final tag = (headers['etag'] ?? headers['content-length'] ?? '').replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return tag.isEmpty ? url : '$url?v=${tag.length > 12 ? tag.substring(0, 12) : tag}';
  }

  @override
  State<ServerLessonVideo> createState() => _ServerLessonVideoState();
}

class _ServerLessonVideoState extends State<ServerLessonVideo> {
  String? _url;

  @override
  void initState() {
    super.initState();
    final u = ServerLessonVideo.urlFor(widget.lessonId, widget.video);
    if (u == null) return;
    () async {
      try {
        // 서버가 영상을 오래 캐시로 내려 주므로, 물어볼 때는 시각을 붙여 캐시를 피한다.
        final ask = '$u?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}';
        final over = ServerLessonVideo.headOverride;
        Map<String, String>? h;
        if (over != null) {
          h = await over(ask);
        } else {
          final r = await http.head(Uri.parse(ask)).timeout(const Duration(seconds: 6));
          if (r.statusCode == 200) h = r.headers;
        }
        if (h != null && mounted) setState(() => _url = ServerLessonVideo.stamped(u, h!));
      } catch (_) {}
    }();
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    if (url == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: LessonVideo(url: url));
  }
}

/// 회차 영상 — 주소가 비었으면 「영상 준비 중」 칸, 있으면 서버에서 바로 틀기(앱에 넣지 않는다). 탭 = 재생/멈춤.
class LessonVideo extends StatefulWidget {
  final String url;
  const LessonVideo({super.key, required this.url});
  @override
  State<LessonVideo> createState() => _LessonVideoState();
}

class _LessonVideoState extends State<LessonVideo> with WidgetsBindingObserver {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.url.isEmpty) return;
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _c = c;
    c.initialize().then((_) {
      if (mounted) setState(() {});
    }).catchError((Object e) {
      debugPrint('LessonVideo: $e');
      if (mounted) setState(() => _failed = true);
    });
    c.addListener(() {
      if (mounted) setState(() {});
    });
  }

  // 앱이 뒤로 가면 영상을 멈춘다(외부 리뷰 12-13)
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && (_c?.value.isPlaying ?? false)) _c!.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  Widget _box(Widget child) => Container(
        key: const ValueKey('memorize-video'),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: AppColors.washiDeep, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
        alignment: Alignment.center,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || _failed) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: _box(Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('🎬', style: TextStyle(fontSize: 36)),
          const SizedBox(height: 6),
          Text(_failed ? tr('영상을 불러오지 못했어요') : tr('영상 준비 중'), style: const TextStyle(fontSize: 12, color: AppColors.sumiLight)),
        ])),
      );
    }
    final v = c.value;
    if (!v.isInitialized) return AspectRatio(aspectRatio: 16 / 9, child: _box(const CircularProgressIndicator()));
    return AspectRatio(
      aspectRatio: v.aspectRatio,
      child: GestureDetector(
        onTap: () {
          if (v.position >= v.duration) c.seekTo(Duration.zero);
          v.isPlaying ? c.pause() : c.play();
        },
        child: _box(Stack(fit: StackFit.expand, children: [
          VideoPlayer(c),
          if (!v.isPlaying) const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white70)),
          Align(alignment: Alignment.bottomCenter, child: VideoProgressIndicator(c, allowScrubbing: true)),
        ])),
      ),
    );
  }
}
