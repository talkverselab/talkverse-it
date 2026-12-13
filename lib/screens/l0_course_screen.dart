import '../services/achievements.dart';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/pane.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../services/ko_reading.dart';
import '../services/script_sync.dart';
import '../services/speak_match.dart';
import '../services/speech_service.dart';
import '../services/l0_audio.dart';
import '../services/usage.dart';
import '../widgets/l0_map.dart';

/// L0 「자주 쓰는 문장」 — 이탈리아어 화자가 많이 쓰는 문장 200개를 상황 묶음(12문장 안팎)으로 배운다(사용자 2026-12-03, 베트남어앱 새 방식).
/// 한 묶음 = 새 단어 → 문법 한 장 → 문장 → 플래시카드(지금까지 배운 문장 누적, 아는 문장만 체크 → 달성률) → 문장 말하기.
/// 묶음 표 `sentences/l0_situations.json`(차례·제목·장소·새 단어·문법 한 장), 문장 `sentences/l0_sentences_it.json` — 둘 다 서버 원고([ScriptSync]). 무료.
/// 학습 기록: 아는 문장은 문장 id 로 남아 그대로 이어지고, 옛 「20문장 일차」 마침 표시는 그 문장이 모두 든 묶음의 마침으로 옮긴다.
class L0Item {
  final String id, it, rd, ko;
  const L0Item(this.id, this.it, this.rd, this.ko);
}

class L0Word {
  final String it, ko;
  const L0Word(this.it, this.ko);
}

class L0Set {
  final String id, title, emoji, place, grammarTitle;
  final List<L0Item> items;
  final List<L0Word> words;
  final List<String> grammar;
  const L0Set(this.id, this.title, this.emoji, this.place, this.items, this.words, this.grammarTitle, this.grammar);
}

class L0Course {
  static const perDay = 12;

  /// 상황 묶음 → 동네 지도 장소(assets/data/map_places.json 의 id, uk 12-13 L0 상황 지도).
  /// 서버 원고(묶음 표)의 꼴은 그대로 두고 앱에서 잇는다 — 이탈리아 동네: 바 = 카페, 광장·공원 = 공원.
  static const mapOf = {
    'greet': 'park', 'know': 'cafe', 'go': 'bus', 'what': 'store', 'who': 'home', 'can': 'hospital', 'must': 'home', 'say': 'school',
    'why': 'cafe', 'metoo': 'restaurant', 'want': 'park', 'see': 'office', 'here': 'subway', 'foryou': 'store', 'thereis': 'restaurant', 'ifand': 'subway',
  };
  static const _kOldDays = 'l0_done_days', _kDone = 'l0_done_sets', _kKnown = 'l0_known';
  static List<L0Set>? _cache;
  static String _rev = '';

  static List<L0Item> parseItems(String raw) => [
        for (final d in ((json.decode(raw) as Map<String, dynamic>)['days'] as List).cast<Map<String, dynamic>>())
          for (final x in (d['sentences'] as List).cast<Map<String, dynamic>>())
            L0Item(x['id'] as String, x['it'] as String, x['rd'] as String? ?? '', x['ko'] as String? ?? ''),
      ];

  /// 묶음 표대로 문장을 나눈다. 표가 없거나 문장과 어긋나면(빠진·겹친·없는 id) 차례대로 12문장씩.
  static List<L0Set> arrange(List<L0Item> all, String? table) {
    try {
      final byId = {for (final x in all) x.id: x};
      final sets = [
        for (final s in ((json.decode(table!) as Map<String, dynamic>)['sets'] as List).cast<Map<String, dynamic>>())
          L0Set(
            s['id'] as String,
            s['title'] as String? ?? '',
            s['emoji'] as String? ?? '💬',
            s['place'] as String? ?? '',
            [for (final id in (s['ids'] as List)) byId[id]!],
            [for (final w in (s['words'] as List? ?? const [])) L0Word('${(w as Map)['it']}', '${w['ko']}')],
            '${(s['grammar'] as Map?)?['title'] ?? ''}',
            [for (final l in ((s['grammar'] as Map?)?['lines'] as List? ?? const [])) '$l'],
          ),
      ];
      final used = [for (final s in sets) ...s.items.map((x) => x.id)];
      if (used.length == all.length && used.toSet().length == all.length) return sets;
    } catch (_) {}
    return [
      for (var i = 0; i < all.length; i += perDay)
        L0Set('b${i ~/ perDay + 1}', trf('{0}묶음', [i ~/ perDay + 1]), '💬', '', all.sublist(i, (i + perDay).clamp(0, all.length)), const [], '', const []),
    ];
  }

  static Future<List<L0Set>> loadSets() async {
    final sync = ScriptSync.instance;
    await sync.init();
    final stamp = '${sync.shownRev}:${UiLang.stamp}';
    if (_cache != null && _rev == stamp) return _cache!;
    _rev = stamp;
    String tr0(String raw) => json.encode(UiLang.deep(json.decode(raw)));
    final all = parseItems(tr0(await sync.load('sentences/l0_sentences_it.json')));
    String? table;
    try {
      table = tr0(await sync.load('sentences/l0_situations.json'));
    } catch (_) {}
    return _cache = arrange(all, table);
  }

  /// 묶음마다의 문장 — 달성률 등 묶음 수·문장만 필요한 곳에서 쓴다.
  static Future<List<List<L0Item>>> load() async => [for (final s in await loadSets()) s.items];

  /// 마친 묶음 번호(1부터). 옛 일차 표시만 있으면 한 번 옮긴다.
  static Future<Set<int>> doneDays() async {
    final p = await Prefs.getInstance();
    final sets = await loadSets();
    var ids = p.getStringList(_kDone);
    if (ids == null) {
      ids = migrate(sets, {for (final s in p.getStringList(_kOldDays) ?? const <String>[]) int.tryParse(s) ?? 0}).toList();
      await p.setStringList(_kDone, ids);
    }
    return {
      for (var i = 0; i < sets.length; i++)
        if (ids.contains(sets[i].id)) i + 1,
    };
  }

  /// 옛 일차(문장 번호 20개씩) 가운데 마친 것 → 문장이 모두 그 안에 든 묶음.
  static Set<String> migrate(List<L0Set> sets, Set<int> oldDays) {
    int dayOf(String id) => ((int.tryParse(id.replaceAll(RegExp(r'\D'), '')) ?? 0) - 1) ~/ 20 + 1;
    return {
      for (final s in sets)
        if (s.items.isNotEmpty && s.items.every((x) => oldDays.contains(dayOf(x.id)))) s.id,
    };
  }

  static Future<void> markDone(int day) async {
    await doneDays();
    final p = await Prefs.getInstance();
    final sets = await loadSets();
    if (day < 1 || day > sets.length) return;
    await p.setStringList(_kDone, ({...?p.getStringList(_kDone), sets[day - 1].id}).toList());
    await Achieve.touch();
  }

  static Future<Set<String>> known() async => ((await Prefs.getInstance()).getStringList(_kKnown) ?? const <String>[]).toSet();

  static Future<void> saveKnown(Set<String> ids) async => (await Prefs.getInstance()).setStringList(_kKnown, ids.toList());

  /// 달성률에 붙이는 한마디 — 낮아도 나무라지 않는다.
  static String praise(int pct) => pct >= 80
      ? tr('아주 잘하고 있어요!')
      : pct >= 50
          ? tr('절반을 넘었어요. 좋아요!')
          : tr('여기까지 온 것만으로 충분해요. 내일 또 봐요.');
}

/// 묶음 목록 — 상황 지도처럼 장소 핀(이모지)으로 늘어놓는다.
class L0CourseScreen extends StatefulWidget {
  const L0CourseScreen({super.key});
  @override
  State<L0CourseScreen> createState() => _L0CourseScreenState();
}

class _L0CourseScreenState extends State<L0CourseScreen> {
  List<L0Set>? _sets;
  Set<int> _done = {};
  List<L0Place> _places = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await L0Course.loadSets();
    final done = await L0Course.doneDays();
    final places = await L0Place.load();
    if (!mounted) return;
    setState(() {
      _sets = d;
      _done = done;
      _places = places;
    });
  }

  Future<void> _open(int day) async {
    final sets = _sets;
    if (sets == null) return;
    Usage.l0Day(day);
    await openFull(context, (_) => L0DayScreen(day: day, sets: sets));
    _load();
  }

  /// 핀을 누르면 그 장소의 묶음 — 하나면 바로 열고, 여럿이면 고르는 창.
  Future<void> _openPlace(L0Place p) async {
    final sets = _sets ?? const <L0Set>[];
    final ds = [for (var i = 0; i < sets.length; i++) if (L0Course.mapOf[sets[i].id] == p.id) i + 1];
    if (ds.isEmpty) return;
    if (ds.length == 1) return _open(ds.first);
    final d = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${p.emoji} ${tr(p.name)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          const SizedBox(height: 6),
          for (final d in ds)
            ListTile(
              leading: Text(sets[d - 1].emoji, style: const TextStyle(fontSize: 20)),
              title: Text('$d. ${sets[d - 1].title}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(trf('{0}문장', [sets[d - 1].items.length]), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              trailing: _done.contains(d) ? const Icon(Icons.check_circle, color: AppColors.matcha) : const Icon(Icons.chevron_right, color: AppColors.muted),
              onTap: () => Navigator.pop(c, d),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (d != null) await _open(d);
  }

  @override
  Widget build(BuildContext context) {
    final sets = _sets;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text(tr('자주 쓰는 문장'))),
      body: sets == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
              children: [
                Text(trf('{0}문장 · 상황 묶음 {1}개 · {2}개 마침', [sets.fold<int>(0, (a, d) => a + d.items.length), sets.length, _done.length]),
                    style: const TextStyle(color: AppColors.sumiLight, fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(tr('이탈리아 사람들이 정말 많이 쓰는 문장을 상황별로 모았어요. 묶음마다 새 단어 → 문법 한 장 → 문장 → 플래시카드 → 말하기 차례로 갑니다.'),
                    style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5)),
                const SizedBox(height: 12),
                // L0 상황 지도(uk 12-13) — 핀 = 장소, 숫자 = 끝낸 묶음/전체
                if (_places.isNotEmpty) ...[
                  L0PlaceMap(
                    places: _places,
                    done: {
                      for (final p in _places)
                        p.id: [for (var i = 0; i < sets.length; i++) if (L0Course.mapOf[sets[i].id] == p.id && _done.contains(i + 1)) i].length,
                    },
                    total: {for (final p in _places) p.id: sets.where((s) => L0Course.mapOf[s.id] == p.id).length},
                    onTap: _openPlace,
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var i = 0; i < sets.length; i++)
                    FractionallySizedBox(
                      widthFactor: 0.485,
                      child: Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12), side: BorderSide(color: _done.contains(i + 1) ? AppColors.matcha : AppColors.line, width: _done.contains(i + 1) ? 1.5 : 1)),
                        child: InkWell(
                          key: ValueKey('l0-day-${i + 1}'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _open(i + 1),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
                            child: Row(children: [
                              Container(
                                width: 40,
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: AppColors.washi, shape: BoxShape.circle, border: Border.all(color: AppColors.line)),
                                child: Text(sets[i].emoji, style: const TextStyle(fontSize: 20)),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${i + 1}. ${sets[i].title}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.sumi, fontSize: 13.5, height: 1.25)),
                                  Text([if (sets[i].place.isNotEmpty) sets[i].place, trf('{0}문장', [sets[i].items.length])].join(' · '),
                                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                                ]),
                              ),
                              if (_done.contains(i + 1)) const Icon(Icons.check_circle, color: AppColors.matcha, size: 18),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              ],
            ),
    );
  }
}

/// 한 묶음 — 새 단어 → 문법 한 장 → 문장 → 플래시카드 → 달성률 → 문장 말하기 → 「마침」.
class L0DayScreen extends StatefulWidget {
  final int day;
  final List<L0Set> sets;
  final int initialStage;
  const L0DayScreen({super.key, required this.day, required this.sets, this.initialStage = 0});
  @override
  State<L0DayScreen> createState() => _L0DayScreenState();
}

class _L0DayScreenState extends State<L0DayScreen> {
  static const _words = 0, _grammar = 1, _sent = 2, _cards = 3, _rateView = 4, _speak = 5;
  late final L0Set _set = widget.sets[widget.day - 1];
  // 플래시카드 = 이번 묶음 + 앞 묶음 전부(누적)
  late final List<L0Item> _review = [..._set.items, for (var i = 0; i < widget.day - 1; i++) ...widget.sets[i].items];
  late int _stage = _skipEmpty(widget.initialStage);
  Set<String> _known = {};
  final Set<String> _flipped = {};
  final Set<String> _spoken = {};
  String? _listening;
  String _heard = '';
  String? _speakError;

  int _skipEmpty(int s) {
    if (s == _words && _set.words.isEmpty) s = _grammar;
    if (s == _grammar && _set.grammar.isEmpty) s = _sent;
    return s;
  }

  @override
  void initState() {
    super.initState();
    L0Audio.ensureLoaded();
    L0Course.known().then((k) {
      if (mounted) setState(() => _known = k);
    });
  }

  @override
  void dispose() {
    L0Audio.stop();
    SpeechService.instance.cancel();
    super.dispose();
  }

  void _go(int s) => setState(() => _stage = _skipEmpty(s));

  void _toggleKnown(L0Item x) {
    setState(() => _known.contains(x.id) ? _known.remove(x.id) : _known.add(x.id));
    L0Course.saveKnown(_known);
  }

  int get _rate => _review.isEmpty ? 0 : (_review.where((x) => _known.contains(x.id)).length * 100 / _review.length).round();

  Future<void> _finish() async {
    await L0Course.markDone(widget.day);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _listen(L0Item x) async {
    await L0Audio.stop();
    setState(() {
      _listening = x.id;
      _heard = '';
      _speakError = null;
    });
    final ok = await SpeechService.instance.listen(
      maxFor: const Duration(seconds: 8),
      onResult: (words, isFinal) {
        if (!mounted || _listening != x.id) return;
        setState(() => _heard = words);
        if (SpeakMatch.pass(x.it, words)) {
          SpeechService.instance.cancel();
          setState(() {
            _spoken.add(x.id);
            _listening = null;
          });
        } else if (isFinal) {
          setState(() => _listening = null);
        }
      },
    );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _listening = null;
        _speakError = SpeechService.instance.lastError ?? tr('음성 인식을 쓸 수 없습니다. 마이크 권한과 Google 음성 인식 설치를 확인해 주세요.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final names = [tr('새 단어'), tr('문법 한 장'), tr('문장'), tr('플래시카드'), tr('달성률'), tr('문장 말하기')];
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text('${_set.title} · ${names[_stage]}'),
        actions: const [KoReadingToggleAction()],
      ),
      body: ListView(
        key: ValueKey('l0-stage-$_stage'),
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
        children: switch (_stage) {
          _words => _wordsBody(),
          _grammar => _grammarBody(),
          _sent => _sentBody(),
          _cards => _cardsBody(),
          _rateView => _rateBody(),
          _ => _speakBody(),
        },
      ),
    );
  }

  Widget _hint(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 10), child: Text(s, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5)));

  Widget _box(Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: AppColors.line)),
            child: child),
      );

  List<Widget> _wordsBody() => [
        _hint(tr('이 묶음에서 처음 만나는 말이에요. 누르면 소리가 나요.')),
        for (final w in _set.words)
          _box(ListTile(
            dense: true,
            onTap: () => L0Audio.speak(w.it),
            title: Text(w.it, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ai)),
            subtitle: Text(w.ko, style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
            trailing: const Icon(Icons.volume_up, size: 18, color: AppColors.muted),
          )),
        const SizedBox(height: 8),
        FilledButton(key: const ValueKey('l0-next-words'), onPressed: () => _go(_grammar), child: Text(tr('문법 한 장 보기'))),
      ];

  List<Widget> _grammarBody() => [
        _box(Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_set.grammarTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.sumi)),
            const SizedBox(height: 10),
            for (final l in _set.grammar)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 7, right: 8), child: Icon(Icons.circle, size: 6, color: AppColors.beni)),
                  Expanded(child: Text(l, style: const TextStyle(fontSize: 14, height: 1.55, color: AppColors.sumi))),
                ]),
              ),
          ]),
        )),
        const SizedBox(height: 8),
        FilledButton(key: const ValueKey('l0-next-grammar'), onPressed: () => _go(_sent), child: Text(tr('문장 보기'))),
      ];

  List<Widget> _sentBody() => [
        _hint(tr('문장을 누르면 소리가 나요. 따라 말해 보세요.')),
        for (final x in _set.items) _card(x, review: false),
        const SizedBox(height: 8),
        FilledButton(key: const ValueKey('l0-to-cards'), onPressed: () => _go(_cards), child: Text(tr('플래시카드로'))),
      ];

  List<Widget> _cardsBody() => [
        _hint(tr('한국어 뜻을 보고 먼저 말해 보세요. 카드를 누르면 답이 보여요. 아는 문장만 체크하세요.')),
        if (widget.day > 1) _hint(trf('이번 묶음 {0}문장 뒤에 앞에서 배운 {1}문장이 이어져요. 언제든 달성률을 보고 넘어가도 됩니다.', [_set.items.length, _review.length - _set.items.length])),
        FilledButton.tonal(key: const ValueKey('l0-rate'), onPressed: () => _go(_rateView), child: Text(tr('달성률 보기'))),
        const SizedBox(height: 10),
        for (final x in _review) _card(x, review: true),
      ];

  List<Widget> _rateBody() {
    final n = _review.where((x) => _known.contains(x.id)).length;
    return [
      const SizedBox(height: 24),
      Center(child: Text('$_rate%', style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, color: AppColors.beni))),
      Center(child: Text(trf('복습한 {0}문장 가운데 {1}문장을 알아요', [_review.length, n]), style: const TextStyle(color: AppColors.sumiLight, fontSize: 13))),
      const SizedBox(height: 10),
      Center(child: Text(L0Course.praise(_rate), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800))),
      const SizedBox(height: 28),
      FilledButton(key: const ValueKey('l0-to-speak'), onPressed: () => _go(_speak), child: Text(tr('문장 말하기로'))),
    ];
  }

  List<Widget> _speakBody() => [
        _hint(tr('마이크를 누르고 문장을 소리 내어 말해 보세요. 맞게 들리면 체크됩니다. 건너뛰어도 괜찮아요.')),
        if (_speakError != null) _hint(_speakError!),
        for (final x in _set.items)
          _box(Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
            child: Row(children: [
              Expanded(
                child: InkWell(
                  onTap: () => L0Audio.speak(x.it),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.it, style: const TextStyle(fontSize: 16.5, height: 1.4, color: AppColors.sumi, fontWeight: FontWeight.w700)),
                    Text(x.ko, style: const TextStyle(fontSize: 12.5, color: AppColors.sumiLight)),
                    if (_listening == x.id) Text(_heard.isEmpty ? tr('듣는 중…') : _heard, style: const TextStyle(fontSize: 12.5, color: AppColors.beni)),
                  ]),
                ),
              ),
              if (_spoken.contains(x.id)) const Icon(Icons.check_circle, color: AppColors.matcha, size: 20),
              IconButton(
                key: ValueKey('l0-mic-${x.id}'),
                tooltip: tr('말하기'),
                icon: Icon(_listening == x.id ? Icons.mic : Icons.mic_none, color: _listening == x.id ? AppColors.beni : AppColors.ai),
                onPressed: () => _listen(x),
              ),
            ]),
          )),
        const SizedBox(height: 8),
        Center(child: Text(trf('{0}/{1}문장 말했어요', [_spoken.length, _set.items.length]), style: const TextStyle(fontSize: 12.5, color: AppColors.sumiLight))),
        const SizedBox(height: 8),
        FilledButton(key: const ValueKey('l0-finish'), onPressed: _finish, child: Text(tr('마침'))),
      ];

  Widget _card(L0Item x, {required bool review}) {
    final open = !review || _flipped.contains(x.id);
    return _box(InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () {
        if (review && !open) {
          setState(() => _flipped.add(x.id));
        }
        L0Audio.speak(x.it);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (review) Text(x.ko, style: const TextStyle(fontSize: 14.5, color: AppColors.sumi, fontWeight: FontWeight.w700)),
              if (open) ...[
                Text(x.it, style: TextStyle(fontSize: 17, height: 1.4, color: review ? AppColors.ai : AppColors.sumi, fontWeight: FontWeight.w700)),
                if (x.rd.isNotEmpty) KoReadingText(x.rd, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                if (!review) Text(x.ko, style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
              ] else
                Text(tr('눌러서 답 보기'), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
          if (review)
            IconButton(
              tooltip: tr('아는 문장'),
              icon: Icon(_known.contains(x.id) ? Icons.check_circle : Icons.check_circle_outline, color: _known.contains(x.id) ? AppColors.matcha : AppColors.muted),
              onPressed: () => _toggleKnown(x),
            )
          else
            const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.volume_up, size: 18, color: AppColors.muted)),
        ]),
      ),
    ));
  }
}
