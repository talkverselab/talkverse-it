import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/embed_env.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/script_sync.dart';

/// 동네 지도의 장소 하나 — `assets/data/map_places.json`(서버 원고가 있으면 그것). 지도 안 자리(0~1) = 그림 지도용 ix·iy.
/// 자리는 모든 나라 지도가 같다(한국어앱 map_places.json 그대로, uk 12-13 L0_MAP_GUIDE) — 이름만 화면 언어로.
class L0Place {
  final String id, name, emoji;
  final double x, y;
  const L0Place(this.id, this.name, this.emoji, this.x, this.y);

  static List<L0Place> parse(String raw) => [
        for (final p in ((jsonDecode(raw) as Map<String, dynamic>)['places'] as List).cast<Map<String, dynamic>>())
          L0Place(p['id'] as String, p['name'] as String, p['emoji'] as String? ?? '📍', ((p['ix'] ?? p['x']) as num).toDouble(), ((p['iy'] ?? p['y']) as num).toDouble()),
      ];

  static Future<List<L0Place>>? _f;
  static void clear() => _f = null;
  static Future<List<L0Place>> load() => _f ??= ScriptSync.instance.load('map_places.json').then(parse).catchError((Object _) => const <L0Place>[]);
}

/// L0 상황 지도 — 서버에 올라온 이탈리아 동네 그림(assets/images/map/l0_town.jpg, 3:2) 위에 장소 핀.
/// 본보기 = 한국어앱 `features/l0/l0_map.dart`, 핀 크기·이름표 칸은 베트남어앱 home_map(44pt 이상·이웃 핀과 겹치지 않게).
class L0PlaceMap extends StatelessWidget {
  final List<L0Place> places;
  final Map<String, int> done; // 장소별 끝낸 묶음 수
  final Map<String, int> total; // 장소별 묶음 수
  final void Function(L0Place) onTap;
  const L0PlaceMap({super.key, required this.places, required this.done, required this.total, required this.onTap});

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 3 / 2,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: const Color(0xFFEAF4E4), borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.line)),
          child: LayoutBuilder(builder: (context, c) {
            // 핀은 누르기 좋게 44pt 이상. 이름표 칸은 이웃 핀 간격(지도 폭의 23%)을 넘지 않게 — 좁은 화면에서 겹치지 않음
            final pin = (c.maxWidth / 11).clamp(44.0, 64.0);
            final slot = (pin * 2.6).clamp(pin, (c.maxWidth * 0.23).clamp(pin, double.infinity));
            return Stack(children: [
              Positioned.fill(
                child: Image.asset(assetPath('assets/images/map/l0_town.jpg'), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              ),
              for (final p in places)
                Positioned(
                  left: (p.x * c.maxWidth - slot / 2).clamp(0.0, (c.maxWidth - slot).clamp(0.0, double.infinity)),
                  top: (p.y * c.maxHeight - pin * 0.9).clamp(0.0, (c.maxHeight - pin * 1.6).clamp(0.0, double.infinity)),
                  width: slot,
                  child: _Pin(place: p, size: pin, done: done[p.id] ?? 0, total: total[p.id] ?? 0, onTap: () => onTap(p)),
                ),
            ]);
          }),
        ),
      );
}

class _Pin extends StatelessWidget {
  final L0Place place;
  final double size;
  final int done, total;
  final VoidCallback onTap;
  const _Pin({required this.place, required this.size, required this.done, required this.total, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final all = total > 0 && done >= total;
    return Semantics(
      button: true,
      label: '${tr(place.name)} $done/$total',
      child: GestureDetector(
        key: ValueKey('l0-pin-${place.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: all ? AppColors.oliva : AppColors.tinta, width: 2),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: Text(place.emoji, style: TextStyle(fontSize: size * 0.46)),
            ),
            if (total > 0)
              Positioned(
                right: -8,
                top: -4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(color: done > 0 ? AppColors.oliva : AppColors.gualdaDeep, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                  child: Text('$done/$total', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white)),
                ),
              ),
          ]),
          const SizedBox(height: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(8)),
            // 칸이 좁으면 칸 폭 안에서 두 줄로 줄인다(바깥 Positioned 폭이 상한)
            child: Text(tr(place.name), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: (size * 0.22).clamp(9.5, 12.5), fontWeight: FontWeight.w800, color: AppColors.tinta, height: 1.15)),
          ),
        ]),
      ),
    );
  }
}
