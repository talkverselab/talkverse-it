import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../services/achievement_service.dart';
import '../services/achievements.dart';

const _gold = Color(0xFFF5B800);

/// 기록이 바뀌면 다시 읽어 그리는 틀.
// 「1 days」가 되지 않게 하루는 따로
String _days(int n) => n == 1 ? tr('1일') : trf('{0}일', [n]);

class AchBuilder extends StatelessWidget {
  final Widget Function(BuildContext, AchSnapshot?) builder;
  const AchBuilder({super.key, required this.builder});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Achieve.tick, AchievementService.instance.changes]),
        builder: (context, _) => FutureBuilder<AchSnapshot>(
            key: ValueKey('${Achieve.tick.value}:${AchievementService.instance.changes.value}'), future: Achieve.cached(), builder: (context, s) => builder(context, s.data)),
      );
}

/// 배우기 맨 위의 요약 띠 — 전체 달성률 · 배지 수 · 연속 일수. 누르면 달성률 탭으로.
class AchSummaryCard extends StatelessWidget {
  final VoidCallback? onTap;
  const AchSummaryCard({super.key, this.onTap});
  @override
  Widget build(BuildContext context) => AchBuilder(builder: (context, s) {
        if (s == null) return const SizedBox(height: 64);
        final got = [for (final b in s.badges) if (b.earned) b.emoji].take(12).join(' ');
        return InkWell(
          key: const ValueKey('ach-summary'),
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
            child: Row(children: [
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox(width: 46, height: 46, child: CircularProgressIndicator(value: s.overall / 100, strokeWidth: 4.5, backgroundColor: AppColors.line, color: AppColors.beni)),
                  Text('${s.overall}%', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: AppColors.sumi)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${trf('배지 {0} / {1}', [s.earned, s.badges.length])}${s.streak > 1 ? ' · 🔥 ${trf('{0}일 연속', [s.streak])}' : ''}',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                  const SizedBox(height: 4),
                  Text(got.isEmpty ? tr('첫 배지를 받아 보세요') : got, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ]),
          ),
        );
      });
}

/// 달성률 탭 — 전체 요약 · 갈래별 막대 · 배지 20개.
class AchievementTab extends StatelessWidget {
  const AchievementTab({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washi,
        appBar: AppBar(title: Text(tr('달성률'))),
        body: AchBuilder(builder: (context, s) {
          if (s == null) return const Center(child: CircularProgressIndicator());
          return ListView(key: const ValueKey('ach-pane'), padding: EdgeInsets.fromLTRB(16, 12, 16, 24 + bottomInset(context)), children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
              child: Row(children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: Stack(alignment: Alignment.center, children: [
                    SizedBox(width: 84, height: 84, child: CircularProgressIndicator(value: s.overall / 100, strokeWidth: 8, backgroundColor: AppColors.line, color: AppColors.beni)),
                    Text('${s.overall}%', key: const ValueKey('ach-overall'), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: AppColors.sumi)),
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('전체 달성률'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.muted)),
                    const SizedBox(height: 6),
                    _stat('🏅', tr('배지'), '${s.earned} / ${s.badges.length}'),
                    _stat('🔥', tr('연속'), _days(s.streak)),
                    _stat('📅', tr('공부한 날'), _days(s.studyDays)),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            Text(tr('갈래별 달성률'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.muted)),
            const SizedBox(height: 8),
            for (final a in s.areas) _bar(a),
            const SizedBox(height: 18),
            Text(trf('배지 {0} / {1}', [s.earned, s.badges.length]), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.muted)),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: MediaQuery.sizeOf(context).width > 560 ? 5 : 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.82,
              children: [for (final b in s.badges) _badge(context, b)],
            ),
          ]);
        }),
      );

  Widget _stat(String e, String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(children: [
          Text(e, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Text(k, style: const TextStyle(fontSize: 13, color: AppColors.sumiLight)),
          const Spacer(),
          Text(v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.sumi)),
        ]),
      );

  Widget _bar(AchArea a) => Container(
        key: ValueKey('ach-area-${a.key}'),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
        child: Column(children: [
          Row(children: [
            Text(a.emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Expanded(child: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.sumi))),
            Text('${a.done} / ${a.total} ${a.unit}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(width: 8),
            SizedBox(width: 44, child: Text(a.complete ? '🏅' : '${a.pct}%', textAlign: TextAlign.right, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: a.done == 0 ? AppColors.muted : AppColors.beni))),
          ]),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: a.rate, minHeight: 7, backgroundColor: AppColors.line, color: a.complete ? _gold : AppColors.beni),
          ),
        ]),
      );

  Widget _badge(BuildContext context, AchBadge b) => InkWell(
        key: ValueKey('ach-badge-${b.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(duration: const Duration(seconds: 2), content: Text('${b.emoji} ${b.title} — ${b.how}${b.earned ? ' (${tr('받음')})' : ''}'))),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: b.earned ? const Color(0xFFFFF6D6) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: b.earned ? _gold : AppColors.line),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Opacity(opacity: b.earned ? 1 : 0.25, child: Text(b.emoji, style: const TextStyle(fontSize: 26))),
            const SizedBox(height: 4),
            Text(b.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, height: 1.2, fontWeight: FontWeight.w700, color: b.earned ? AppColors.sumi : AppColors.muted)),
          ]),
        ),
      );
}
