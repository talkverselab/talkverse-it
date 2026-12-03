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
import '../services/l0_audio.dart';
import '../services/usage.dart';

/// L0 「자주 쓰는 문장」 — 이탈리아어 화자가 많이 쓰는 문장 200개, 하루 20문장 × 10일(사용자 지시 2026-12-02, 베트남어앱 구조).
/// 2일차부터 맨 위에 누적 복습: 한국어 뜻을 보고 말해 본 뒤 카드를 뒤집고, 아는 문장만 체크한다. 달성률은 낮아도 그대로 보여 주고 칭찬만 한다.
/// 소리는 서버 녹음이 있으면 녹음, 없으면 기기 음성([L0Audio]). 자료 `assets/data/sentences/l0_sentences_it.json`(서버 원고가 있으면 그것 — [ScriptSync]). 무료.
class L0Item {
  final String id, it, rd, ko;
  const L0Item(this.id, this.it, this.rd, this.ko);
}

class L0Course {
  static const perDay = 20;
  static const _kDone = 'l0_done_days', _kKnown = 'l0_known';
  static List<List<L0Item>>? _cache;
  static String _rev = '';

  static List<List<L0Item>> parse(String raw) => [
        for (final d in ((json.decode(raw) as Map<String, dynamic>)['days'] as List).cast<Map<String, dynamic>>())
          [
            for (final x in (d['sentences'] as List).cast<Map<String, dynamic>>())
              L0Item(x['id'] as String, x['it'] as String, x['rd'] as String? ?? '', x['ko'] as String? ?? ''),
          ],
      ];

  static Future<List<List<L0Item>>> load() async {
    final sync = ScriptSync.instance;
    await sync.init();
    final stamp = '${sync.shownRev}:${UiLang.stamp}';
    if (_cache != null && _rev == stamp) return _cache!;
    _rev = stamp;
    return _cache = parse(json.encode(UiLang.deep(json.decode(await sync.load('sentences/l0_sentences_it.json')))));
  }

  static Future<Set<int>> doneDays() async =>
      {for (final s in (await Prefs.getInstance()).getStringList(_kDone) ?? const <String>[]) int.tryParse(s) ?? 0}..remove(0);

  static Future<void> markDone(int day) async {
    final p = await Prefs.getInstance();
    final s = (p.getStringList(_kDone) ?? <String>[]).toSet()..add('$day');
    await p.setStringList(_kDone, s.toList());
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

class L0CourseScreen extends StatefulWidget {
  const L0CourseScreen({super.key});
  @override
  State<L0CourseScreen> createState() => _L0CourseScreenState();
}

class _L0CourseScreenState extends State<L0CourseScreen> {
  List<List<L0Item>>? _days;
  Set<int> _done = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await L0Course.load();
    final done = await L0Course.doneDays();
    if (!mounted) return;
    setState(() {
      _days = d;
      _done = done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = _days;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text(tr('L0 자주 쓰는 문장'))),
      body: days == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
              children: [
                Text(trf('{0}문장 · 하루 {1}문장 · {2}/{3}일 마침', [days.fold<int>(0, (a, d) => a + d.length), L0Course.perDay, _done.length, days.length]),
                    style: const TextStyle(color: AppColors.sumiLight, fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(tr('이탈리아 사람들이 정말 많이 쓰는 문장입니다. 2일차부터는 앞에서 배운 문장을 먼저 복습해요.'), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5)),
                const SizedBox(height: 12),
                for (var i = 0; i < days.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: AppColors.line)),
                      child: ListTile(
                        key: ValueKey('l0-day-${i + 1}'),
                        leading: Icon(_done.contains(i + 1) ? Icons.check_circle : Icons.radio_button_unchecked, color: _done.contains(i + 1) ? AppColors.matcha : AppColors.muted),
                        title: Text(trf('{0}일차', [i + 1]), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.sumi)),
                        subtitle: Text('${days[i].first.it} …', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
                        onTap: () async {
                          Usage.l0Day(i + 1);
                          await openFull(context, (_) => L0DayScreen(day: i + 1, days: days));
                          _load();
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// 하루치 — (2일차부터) 누적 복습 → 오늘 문장 20개 → 「마침」.
class L0DayScreen extends StatefulWidget {
  final int day;
  final List<List<L0Item>> days;
  const L0DayScreen({super.key, required this.day, required this.days});
  @override
  State<L0DayScreen> createState() => _L0DayScreenState();
}

class _L0DayScreenState extends State<L0DayScreen> {
  late final List<L0Item> _review = [for (var i = 0; i < widget.day - 1; i++) ...widget.days[i]];
  late final List<L0Item> _today = widget.days[widget.day - 1];
  late bool _reviewing = _review.isNotEmpty;
  Set<String> _known = {};
  final Set<String> _flipped = {};
  bool _showRate = false;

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
    super.dispose();
  }

  void _toggleKnown(L0Item x) {
    setState(() => _known.contains(x.id) ? _known.remove(x.id) : _known.add(x.id));
    L0Course.saveKnown(_known);
  }

  int get _rate => _review.isEmpty ? 0 : (_review.where((x) => _known.contains(x.id)).length * 100 / _review.length).round();

  Future<void> _finish() async {
    await L0Course.markDone(widget.day);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text(_reviewing ? trf('{0}일차 · 누적 복습', [widget.day]) : trf('{0}일차 · 오늘 문장', [widget.day])),
        actions: const [KoReadingToggleAction()],
      ),
      body: _reviewing ? _reviewBody() : _todayBody(),
    );
  }

  Widget _reviewBody() {
    final pad = EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context));
    if (_showRate) {
      final n = _review.where((x) => _known.contains(x.id)).length;
      return ListView(padding: pad, children: [
        const SizedBox(height: 24),
        Center(child: Text('$_rate%', style: const TextStyle(fontSize: 56, fontWeight: FontWeight.w900, color: AppColors.beni))),
        Center(child: Text(trf('복습한 {0}문장 가운데 {1}문장을 알아요', [_review.length, n]), style: const TextStyle(color: AppColors.sumiLight, fontSize: 13))),
        const SizedBox(height: 10),
        Center(child: Text(L0Course.praise(_rate), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.sumi, fontSize: 16, fontWeight: FontWeight.w800))),
        const SizedBox(height: 28),
        FilledButton(key: const ValueKey('l0-to-today'), onPressed: () => setState(() => _reviewing = false), child: Text(tr('오늘 문장 보기'))),
      ]);
    }
    return ListView(padding: pad, children: [
      Text(tr('한국어 뜻을 보고 먼저 말해 보세요. 카드를 누르면 답이 보여요. 아는 문장만 체크하세요.'), style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5)),
      const SizedBox(height: 10),
      for (final x in _review) _card(x, review: true),
      const SizedBox(height: 8),
      FilledButton(key: const ValueKey('l0-rate'), onPressed: () => setState(() => _showRate = true), child: Text(tr('달성률 보기'))),
    ]);
  }

  Widget _todayBody() => ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)),
        children: [
          Text(tr('문장을 누르면 소리가 나요. 따라 말해 보세요.'), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 10),
          for (final x in _today) _card(x, review: false),
          const SizedBox(height: 8),
          FilledButton(key: const ValueKey('l0-finish'), onPressed: _finish, child: Text(tr('마침'))),
        ],
      );

  Widget _card(L0Item x, {required bool review}) {
    final open = !review || _flipped.contains(x.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: const BorderSide(color: AppColors.line)),
        child: InkWell(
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
        ),
      ),
    );
  }
}
