import '../services/dialogue_audio.dart';
import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/pane.dart';
import '../core/theme.dart';
import '../data/entitlement.dart';
import '../services/dialogue_service.dart';
import '../services/usage.dart';
import '../services/ko_reading.dart';
import '../widgets/lemma_chips.dart';
import '../services/learner_prefs.dart';
import '../services/tts_service.dart';
import '../widgets/episode_play_pane.dart';
import '../widgets/it_decor.dart';
import 'dialogue_card_screen.dart';

/// 회화 홈(주제 목록) → 편 목록 → 편 화면 — 일본어앱 시안 02 「만화책 읽기형」을 옮김(2026-11-03, 이 앱 시안 it-01).
/// 회화 = R0~R5 편 파일(서버에 새 판이 있으면 그것 — dialogue_service.dart·script_sync.dart).
/// 아이패드: 홈 맨 위 「오늘의 컷」(그림 + 아래 대사 띠), 편 화면 = 왼쪽 대화 스크립트 + 오른쪽 큰 장면 컷(말풍선 없음) + 하단 재생 컨트롤.
/// 폰: 각 단계가 push, 재생은 전체 화면(컷 위·스크립트 아래).
class DialogueHomeScreen extends StatefulWidget {
  const DialogueHomeScreen({super.key});
  @override
  State<DialogueHomeScreen> createState() => _DialogueHomeScreenState();
}

class _DialogueHomeScreenState extends State<DialogueHomeScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    DialogueService.instance.ensureLoaded().then((_) {
      if (mounted) setState(() => _loading = false);
    });
    DialogueService.instance.revision.addListener(_reload);
  }

  // 서버 원고를 뒤에서 받아 다시 읽으면 목록을 새로 그린다
  void _reload() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    DialogueService.instance.revision.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final svc = DialogueService.instance;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text(tr('회화'), style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 16)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.beni))
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
              children: [
                // 묶음 태그 줄(「⭐ 토크버스 필수 회화」) — 서버 원고의 series 만 보고 맨 위에(12-14 uk)
                for (final se in svc.seriesNames)
                  _IslandRow(
                    lv: '',
                    island: '',
                    series: se,
                    count: svc.seriesList(se).length,
                    onTap: () => openPane(context, (_) => DialogueListScreen(region: '', island: '', series: se)),
                  ),
                if (svc.seriesNames.isNotEmpty) const SizedBox(height: 6),
                const TodayCutCard(),
                const SizedBox(height: 10),
                for (final lv in svc.regions)
                  if (svc.count(lv) > 0) ...[
                    _LevelHeader(lv: lv, count: svc.count(lv)),
                    for (final isl in svc.islandsOf(lv))
                      _IslandRow(
                        lv: lv,
                        island: isl,
                        count: svc.list(region: lv, island: isl).length,
                        onTap: () => openPane(context, (_) => DialogueListScreen(region: lv, island: isl)),
                      ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
    );
  }
}

/// 「오늘의 컷」 — 마지막으로 열었던 편(없으면 현재 레벨 첫 편)의 장면 컷 + 읽기 시작(시안 02 홈).
/// 홈·회화 홈 공용(시안 02-1).
class TodayCutCard extends StatelessWidget {
  const TodayCutCard({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = DialogueService.instance;
    final last = svc.lastOpenedId != null ? svc.byId(svc.lastOpenedId!) : null;
    final d = last ?? (svc.all.isNotEmpty ? svc.all.first : null);
    if (d == null) return const SizedBox.shrink();
    final wide = isWide(context);
    final t = d.turns.first;
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(tr(last == null ? '오늘의 컷' : '이어서 읽기'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.beni, letterSpacing: 1)),
      const SizedBox(height: 4),
      Text('${d.emoji} ${d.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.sumi)),
      const SizedBox(height: 2),
      Text('${tr(DialogueService.levelKo[d.region] ?? d.region)} · ${tr(DialogueService.islandKo[d.island] ?? d.island)} · ${trf('{0}턴', [d.turns.length])}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      const SizedBox(height: 6),
      Text(d.sceneShown, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.sumiLight, height: 1.4)),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: () => openFull(context, (_) => DialogueScreen(dialogue: d)),
        style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder(), visualDensity: VisualDensity.compact),
        icon: const Icon(Icons.menu_book_rounded, size: 18),
        label: Text(tr('읽기 시작'), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    ]);
    // 화면 폭이 아니라 이 카드가 놓인 칸의 폭으로 좌우/위아래를 고른다(아이패드 왼쪽 좁은 칸에서 말풍선이 잘리던 문제)
    return LayoutBuilder(builder: (context, c) {
      final side = wide && c.maxWidth >= 560;
      final cut = SizedBox(height: side ? 230 : 216, child: SceneCut(dialogue: d, turn: t, bubble: true)); // 그림 + 아래 대사 띠(2026-11-04)
      return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(16), boxShadow: kCardShadow),
      child: side
          ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(flex: 5, child: cut), const SizedBox(width: 14), Expanded(flex: 6, child: info)])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cut, const SizedBox(height: 10), info]),
      );
    });
  }
}

class _LevelHeader extends StatelessWidget {
  final String lv;
  final int count;
  const _LevelHeader({required this.lv, required this.count});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
        child: Row(children: [
          GradText(lv.replaceFirst('R', 'L'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(width: 8),
          Text(tr(DialogueService.levelKo[lv] ?? lv), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.sumi)),
          const SizedBox(width: 8),
          Text(trf('{0}편', [count]), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ]),
      );
}

class _IslandRow extends StatelessWidget {
  final String lv;
  final String island;
  final int count;
  final VoidCallback onTap;
  /// 묶음 태그 줄이면 그 이름(주제 대신).
  final String? series;
  const _IslandRow({required this.lv, required this.island, required this.count, required this.onTap, this.series});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14), boxShadow: kCardShadow),
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            onTap: onTap,
            leading: Text(series != null ? '⭐' : DialogueService.islandEmoji[island] ?? '💬', style: const TextStyle(fontSize: 26)),
            title: Text(series != null ? tr(series!) : tr(DialogueService.islandKo[island] ?? island), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
            subtitle: Text(trf('{0}편', [count]), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          ),
        ),
      );
}

/// 주제의 편 목록.
class DialogueListScreen extends StatelessWidget {
  final String region;
  final String island;
  /// 묶음 태그 목록이면 그 이름(레벨·주제 대신).
  final String? series;
  const DialogueListScreen({super.key, required this.region, required this.island, this.series});

  @override
  Widget build(BuildContext context) {
    final list = series != null ? DialogueService.instance.seriesList(series!) : DialogueService.instance.list(region: region, island: island);
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Text(series != null ? '⭐ ${tr(series!)}' : '${DialogueService.islandEmoji[island] ?? ''} ${tr(DialogueService.islandKo[island] ?? island)} · ${tr(DialogueService.levelKo[region] ?? region)}',
            style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15)),
      ),
      body: ListView.separated(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final d = list[i];
          return Container(
            decoration: BoxDecoration(color: AppColors.washi, border: Border.all(color: AppColors.line), borderRadius: BorderRadius.circular(14), boxShadow: kCardShadow),
            child: Material(
              color: Colors.transparent,
              child: ListTile(
                onTap: () async {
                  if (await Entitlement.gate(context, Entitlement.dialogueOpen(d)) && context.mounted) openFull(context, (_) => DialogueScreen(dialogue: d));
                },
                leading: Text(d.emoji, style: const TextStyle(fontSize: 24)),
                title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (d.series != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(color: AppColors.beni, borderRadius: BorderRadius.circular(5)),
                      child: Text('★ ${tr('필수')}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  Text(d.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                ]),
                subtitle: Text(d.sceneShown, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.3)),
                trailing: Entitlement.dialogueOpen(d) ? Text(trf('{0}턴', [d.turns.length]), style: const TextStyle(fontSize: 11, color: AppColors.muted)) : const LockBadge(),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 편 화면 — 시안 02 만화책 읽기형. 아이패드: 왼쪽 대화 스크립트 + 오른쪽 큰 장면 컷(같은 패널, ▶ 로 순차 재생).
/// 폰: 버블 목록 + 맨 위 「▶ 모든 문장 듣기」(전체 화면 재생).
class DialogueScreen extends StatefulWidget {
  final Dialogue dialogue;
  const DialogueScreen({super.key, required this.dialogue});
  @override
  State<DialogueScreen> createState() => _DialogueScreenState();
}

class _DialogueScreenState extends State<DialogueScreen> {
  Dialogue get d => widget.dialogue;

  @override
  void initState() {
    super.initState();
    DialogueService.instance.setLastOpened(d.id);
    Usage.dialogue(d);
  }

  @override
  void dispose() {
    TtsService.instance.stop();
    super.dispose();
  }

  void _openPlay({int at = 0}) => openFull(context, (_) => _PlayFull(dialogue: d, at: at));

  @override
  Widget build(BuildContext context) {
    if (!Entitlement.dialogueOpen(d)) return LockedDialogue(dialogue: d);
    final wide = isWide(context);
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(
        title: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${d.emoji} ${d.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 2),
          Text('${tr(DialogueService.levelKo[d.region] ?? d.region)} · ${tr(DialogueService.islandKo[d.island] ?? d.island)} · ${d.turns.length}${tr('턴')}',
              style: const TextStyle(color: AppColors.muted, fontSize: 10, letterSpacing: 1)),
        ]),
        actions: [
          if (d.turns.any((t) => t.rd.isNotEmpty)) const KoReadingToggleAction(),
          IconButton(
            tooltip: tr('그림 카드(글자 없이)'),
            icon: const Icon(Icons.style_outlined, color: AppColors.ai),
            onPressed: () => openFull(context, (_) => DialogueCardScreen(dialogue: d)),
          ),
        ],
      ),
      body: wide
          ? EpisodePlayPane(key: ValueKey(d.id), dialogue: d, autoPlay: false)
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openPlay(),
                      style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: const StadiumBorder()),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(tr('모든 문장 듣기'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Text(d.sceneShown, style: const TextStyle(fontSize: 12, color: AppColors.sumiLight, height: 1.4)),
              ),
              const BrushDivider(height: 2),
              Expanded(
                child: ListView.builder(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + bottomInset(context)),
                  itemCount: d.turns.length,
                  itemBuilder: (context, i) => _Bubble(d: d, t: d.turns[i], onPlayFrom: () => _openPlay(at: i)),
                ),
              ),
            ]),
    );
  }
}

class _PlayFull extends StatelessWidget {
  final Dialogue dialogue;
  final int at;
  const _PlayFull({required this.dialogue, required this.at});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washi,
        appBar: AppBar(
          title: Text('${dialogue.emoji} ${dialogue.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15)),
          actions: [if (dialogue.turns.any((t) => t.rd.isNotEmpty)) const KoReadingToggleAction()],
        ),
        body: EpisodePlayPane(dialogue: dialogue, initialIndex: at),
      );
}

class _Bubble extends StatelessWidget {
  final Dialogue d;
  final DialogueTurn t;
  final VoidCallback onPlayFrom;
  const _Bubble({required this.d, required this.t, required this.onPlayFrom});

  @override
  Widget build(BuildContext context) {
    final me = t.speaker == 'A';
    final name = d.speakerName(t.speaker);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: me ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!me) _avatar(name),
          Flexible(
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: me ? AppColors.beni.withValues(alpha: 0.08) : AppColors.washi,
                border: Border.all(color: AppColors.line),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(me ? 16 : 4),
                  bottomRight: Radius.circular(me ? 4 : 16),
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(name, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => speakTurn(d, t),
                    child: const Icon(Icons.volume_up, size: 16, color: AppColors.beni),
                  ),
                  const SizedBox(width: 4),
                  InkWell(onTap: onPlayFrom, child: const Icon(Icons.play_circle_outline, size: 16, color: AppColors.ai)),
                ]),
                const SizedBox(height: 4),
                LemmaText(turn: t, text: LearnerPrefs.fill(t.tl), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.sumi, height: 1.35)),
                if (t.gloss.isNotEmpty) Text(t.gloss, style: const TextStyle(fontSize: 11.5, color: AppColors.ai, fontWeight: FontWeight.w600)),
                if (t.rd.isNotEmpty) KoReadingText(LearnerPrefs.fill(t.rd, ko: true), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 3),
                Text(LearnerPrefs.fill(t.ko, ko: true), style: const TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.35)),
                if (t.note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('💡 ${t.note}', style: const TextStyle(fontSize: 11, color: AppColors.beniDeep, height: 1.35)),
                ],
              ]),
            ),
          ),
          if (me) _avatar(name),
        ],
      ),
    );
  }

  Widget _avatar(String name) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: CircleAvatar(
          radius: 14,
          backgroundColor: AppColors.washiDeep,
          child: Text(name.isEmpty ? '?' : name.characters.first, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.sumi)),
        ),
      );
}

/// 잠긴 편(이용권 필요, PAYWALL_SPEC §3) — 무엇인지 보여 주고 결제 화면으로.
class LockedDialogue extends StatefulWidget {
  final Dialogue dialogue;
  const LockedDialogue({super.key, required this.dialogue});
  @override
  State<LockedDialogue> createState() => LockedDialogueState();
}

class LockedDialogueState extends State<LockedDialogue> {
  @override
  Widget build(BuildContext context) {
    final d = widget.dialogue;
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: AppBar(title: Text('${d.emoji} ${d.title}', style: const TextStyle(color: AppColors.sumi, fontWeight: FontWeight.w800, fontSize: 15))),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const LockBadge(size: 40),
            const SizedBox(height: 12),
            Text(tr('이용권이 있으면 열리는 회화예요'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.sumi)),
            const SizedBox(height: 6),
            Text(d.sceneShown, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                await Entitlement.showPaywall(context);
                if (!mounted) return;
                setState(() {});
                if (Entitlement.dialogueOpen(d)) Navigator.of(this.context).pushReplacement(MaterialPageRoute(builder: (_) => DialogueScreen(dialogue: d)));
              },
              child: Text(tr('이용권 보기')),
            ),
          ]),
        ),
      ),
    );
  }
}

/// 묶음 태그 이름(서버 원고의 `series`) — 화면 문구 추출기가 번역 원본에 넣도록 여기 tr() 로 적어 둔다.
List<String> seriesTextKeys() => [tr('토크버스 필수 회화')];
