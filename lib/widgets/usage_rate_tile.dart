import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/usage.dart';
import 'legal_links.dart';

/// 프로필의 열람률 한 칸 — 유료 화면 중 연 수/전체 + 환불 기준 한 줄(누르면 환불 규정).
/// 로그인하지 않았거나 서버가 답하지 않으면 아무것도 그리지 않는다.
class UsageRateTile extends StatefulWidget {
  const UsageRateTile({super.key});
  @override
  State<UsageRateTile> createState() => _UsageRateTileState();
}

class _UsageRateTileState extends State<UsageRateTile> {
  late final Future<({int viewed, int total, int cut})?> _f = Usage.summary();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (context, s) {
          final v = s.data;
          if (v == null) return const SizedBox.shrink();
          final pct = (v.viewed * 100 / v.total).floor();
          return Material(
            type: MaterialType.transparency,
            child: ListTile(
              leading: const Icon(Icons.menu_book_outlined, color: AppColors.muted),
              title: Text(trf('유료 화면 열람 {0}/{1} ({2}%)', [v.viewed, v.total, pct])),
              subtitle: Text('${Usage.refundLine(v.cut)} · ${tr('환불 규정')}', style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.open_in_new, size: 18, color: AppColors.muted),
              onTap: () => Legal.open(Usage.refundUrl),
            ),
          );
        },
      );
}
