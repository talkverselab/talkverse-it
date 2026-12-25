import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../services/content_sync.dart';
import '../widgets/it_decor.dart';

/// 그림(장면 컷·단어 그림) 내려받기 — 개수·크기를 보여 주고 물은 뒤에만 받는다(외부 리뷰 12-13).
/// 「나중에」·「그만 받고 앱 열기」 = 멈추고, 같은 그림 버전은 켤 때 다시 묻지 않는다(사용자 승인 2026-12-25).
/// 이어 받기는 프로필 → 설정 → 「그림 내려받기」 — 그때는 [next] 없이 열고, 끝나거나 닫으면 설정으로 돌아간다.
class SyncScreen extends StatefulWidget {
  final Widget? next;

  /// 한 번 지나갔으면 다시 보이지 않는다 — 화면 언어를 고르면 앱 전체가 새로 그려져 이 화면이 또 나온다.
  static bool passed = false;

  const SyncScreen({super.key, this.next});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _sync = ContentSync.instance;
  bool _left = false;
  bool _started = false;
  bool _listing = false; // 설정에서 열었을 때 그림 목록을 받는 중
  int _failed = 0;
  int _run = 0; // 몇 번째 받기인가 — 멈춘 앞 받기가 늦게 끝나며 「받지 못함」을 띄우지 않게
  late (int, int) _size = _sync.estimate; // 받는 동안 줄어들지 않게 시작할 때 값

  bool get _settings => widget.next == null;

  @override
  void initState() {
    super.initState();
    if (_settings && !_sync.listed) _list();
  }

  @override
  void dispose() {
    if (_started && !_left) _sync.cancel(); // 뒤로 가기로 나가도 뒤에서 몰래 받지 않는다
    super.dispose();
  }

  Future<void> _list() async {
    setState(() => _listing = true);
    await _sync.ensureListed();
    if (!mounted) return;
    setState(() {
      _listing = false;
      _size = _sync.estimate;
    });
  }

  Future<void> _start() async {
    final run = ++_run;
    setState(() {
      _started = true;
      _failed = 0;
      _size = _sync.estimate;
    });
    await _sync.download();
    if (!mounted || _left || run != _run) return;
    if (_sync.missing > 0) {
      setState(() => _failed = _sync.missing);
    } else {
      _go();
    }
  }

  /// 설정에서 멈추기 — 남은 개수를 다시 보인다.
  void _stop() {
    _sync.cancel();
    _run++;
    setState(() {
      _started = false;
      _failed = 0;
      _size = _sync.estimate;
    });
  }

  void _later() {
    _sync.later();
    _go();
  }

  void _go() {
    if (_left) return;
    _left = true;
    final next = widget.next;
    if (next == null) {
      Navigator.of(context).pop();
      return;
    }
    SyncScreen.passed = true;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      pageBuilder: (_, _, _) => next,
      transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      transitionDuration: const Duration(milliseconds: 350),
    ));
  }

  static const _body = TextStyle(fontSize: 13, color: AppColors.sumiLight, height: 1.5);
  static const _bold = TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.sumi);

  Widget _text(String t, [TextStyle style = _body]) => Text(t, textAlign: TextAlign.center, style: style);

  Widget _primary(String t, VoidCallback f) => FilledButton(
        onPressed: f,
        style: FilledButton.styleFrom(backgroundColor: AppColors.beni, foregroundColor: Colors.white, shape: const StadiumBorder(), minimumSize: const Size.fromHeight(48)),
        child: Text(t, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _secondary(String t, VoidCallback f) => OutlinedButton(
        onPressed: f,
        style: OutlinedButton.styleFrom(foregroundColor: AppColors.sumi, side: const BorderSide(color: AppColors.line), shape: const StadiumBorder(), minimumSize: const Size.fromHeight(46)),
        child: Text(t, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
      );

  List<Widget> _ask() {
    if (_listing) return const [Center(child: CircularProgressIndicator(color: AppColors.beni))];
    if (_settings && !_sync.listed) {
      return [
        _text(tr('그림 목록을 받지 못했습니다. 네트워크를 확인해 주세요.')),
        const SizedBox(height: 22),
        _primary(tr('다시 시도'), _list),
        const SizedBox(height: 10),
        _secondary(tr('닫기'), _go),
      ];
    }
    final (n, mb) = _size;
    if (_settings && n == 0) {
      return [
        _text(tr('그림을 모두 받았습니다.'), _bold),
        const SizedBox(height: 22),
        _secondary(tr('닫기'), _go),
      ];
    }
    return [
      if (!_settings) ...[
        _text(tr('처음 한 번만 그림을 내려받습니다. 다음부터는 바로 열립니다.')),
        const SizedBox(height: 10),
      ],
      _text(trf('그림 {0}장 · 약 {1}MB', [n, mb]), _bold),
      const SizedBox(height: 6),
      _text(tr('Wi-Fi 에서 받기를 권합니다. 모바일 데이터로 받으면 요금이 들 수 있습니다.')),
      if (!_settings) ...[
        const SizedBox(height: 6),
        _text(tr('나중에 프로필의 「그림 내려받기」에서 이어 받을 수 있습니다.')),
      ],
      const SizedBox(height: 22),
      _primary(tr('지금 받기'), _start),
      const SizedBox(height: 10),
      _settings ? _secondary(tr('닫기'), _go) : _secondary(tr('나중에 — 그림은 볼 때마다 받기'), _later),
    ];
  }

  List<Widget> _progress(SyncProgress p) {
    final (n, mb) = _size;
    return [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(value: p.total == 0 ? null : p.ratio, minHeight: 10, backgroundColor: AppColors.washiDeep, color: AppColors.beni),
      ),
      const SizedBox(height: 10),
      _text('${p.done} / ${p.total}   ·   ${trf('그림 {0}장 · 약 {1}MB', [n, mb])}', const TextStyle(fontSize: 12, color: AppColors.muted)),
      const SizedBox(height: 28),
      if (_failed > 0) ...[
        _text(trf('그림 {0}장을 받지 못했습니다.', [_failed]), const TextStyle(fontSize: 13, color: AppColors.beni, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        _primary(tr('다시 시도'), _start),
        const SizedBox(height: 10),
      ],
      if (_settings)
        _failed > 0 ? _secondary(tr('닫기'), _go) : _secondary(tr('멈추기'), _stop)
      else
        _secondary(_failed > 0 ? tr('앱 열기') : tr('그만 받고 앱 열기'), _later),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.washi,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: ValueListenableBuilder<SyncProgress>(
                  valueListenable: _sync.progress,
                  builder: (context, p, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(child: GradText(tr('이탈리아어유니버스'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900))),
                    const SizedBox(height: 28),
                    _text(_started && _failed == 0 ? tr('그림 준비 중') : tr('그림 내려받기'), const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.sumi)),
                    const SizedBox(height: 14),
                    ...(_started ? _progress(p) : _ask()),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}
