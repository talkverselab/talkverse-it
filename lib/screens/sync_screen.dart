import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/content_sync.dart';
import '../widgets/it_decor.dart';

/// 시작 로딩 화면 — 그림(장면 컷·단어 그림)을 기기에 내려받는 동안 진행률을 보이고, 끝나면 홈으로.
/// 「나중에」 = 앱을 먼저 열고 뒤에서 계속 받는다(일본어앱 sync_screen 을 옮김, 2026-11-04).
class SyncScreen extends StatefulWidget {
  final Widget next;

  /// 한 번 지나갔으면 다시 보이지 않는다 — 화면 언어를 고르면 앱 전체가 새로 그려져 이 화면이 또 나온다.
  static bool passed = false;

  const SyncScreen({super.key, required this.next});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  bool _left = false;
  bool _started = false; // 묻고 나서 받는다 — 용량·데이터 요금 안내 뒤 「지금 받기」(외부 리뷰 12-13)
  int _failed = 0;

  void _start() {
    setState(() => _started = true);
    ContentSync.instance.download().then((_) async {
      if (!mounted || _left) return;
      final p = ContentSync.instance.progress.value;
      _failed = p.total - p.done;
      if (_failed > 0) {
        setState(() {}); // 받지 못한 그림 수를 잠깐 알리고 넘어간다(다음에 켤 때 다시 받음)
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!mounted || _left) return;
      }
      _go();
    });
  }

  void _go() {
    if (_left) return;
    _left = true;
    SyncScreen.passed = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, _, _) => widget.next,
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      transitionDuration: const Duration(milliseconds: 350),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final (n, mb) = ContentSync.instance.estimate;
    return Scaffold(
      backgroundColor: AppColors.washi,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ValueListenableBuilder<SyncProgress>(
                valueListenable: ContentSync.instance.progress,
                builder: (context, p, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: GradText(tr('이탈리아어유니버스'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900))),
                  const SizedBox(height: 28),
                  Text(_started ? tr('그림 준비 중') : tr('그림 내려받기'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                  const SizedBox(height: 8),
                  Text(tr('처음 한 번만 그림을 내려받습니다. 다음부터는 바로 열립니다.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.5)),
                  if (!_started) ...[
                    const SizedBox(height: 10),
                    Text(trf('그림 {0}장 · 약 {1}MB', [n, mb]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                    const SizedBox(height: 6),
                    Text(tr('Wi-Fi 에서 받기를 권합니다. 모바일 데이터로 받으면 요금이 들 수 있습니다.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: AppColors.sumiLight, height: 1.5)),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _start,
                      style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder(), minimumSize: const Size.fromHeight(48)),
                      child: Text(tr('지금 받기'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _go,
                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.sumi, side: const BorderSide(color: AppColors.line), shape: const StadiumBorder()),
                      child: Text(tr('나중에 — 그림은 볼 때마다 받기'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ] else ...[
                  const SizedBox(height: 22),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: p.total == 0 ? null : p.ratio, minHeight: 10, backgroundColor: AppColors.washiDeep, color: AppColors.beni),
                  ),
                  const SizedBox(height: 10),
                  Text('${p.done} / ${p.total}   ·   ${trf('그림 {0}장 · 약 {1}MB', [n, mb])}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  if (_failed > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(trf('그림 {0}장을 받지 못했습니다. 다음에 앱을 켤 때 다시 받습니다.', [_failed]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: AppColors.beni, fontWeight: FontWeight.w700)),
                    ),
                  const SizedBox(height: 28),
                  OutlinedButton(
                    onPressed: _go,
                    style: OutlinedButton.styleFrom(foregroundColor: AppColors.sumi, side: const BorderSide(color: AppColors.line), shape: const StadiumBorder()),
                    child: Text(tr('나중에 — 앱 먼저 열기(뒤에서 계속 받음)'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
