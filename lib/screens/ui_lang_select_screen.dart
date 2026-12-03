import 'package:flutter/material.dart';

import '../core/l10n.dart';
import '../core/theme.dart';

/// 화면 언어 고르기 — 처음 켤 때 한 번, 그 뒤에는 프로필 설정에서(사용자 지시 2026-12-03).
/// [onDone] 이 있으면 고른 뒤 그것을 부르고(첫 실행), 없으면 고르는 즉시 앱 전체가 새 언어로 다시 뜬다.
class UiLangSelectScreen extends StatefulWidget {
  final VoidCallback? onDone;
  const UiLangSelectScreen({super.key, this.onDone});

  @override
  State<UiLangSelectScreen> createState() => _UiLangSelectScreenState();
}

class _UiLangSelectScreenState extends State<UiLangSelectScreen> {
  late String _pick = UiLang.chosen ? UiLang.code : UiLang.guess();
  bool _busy = false;

  Future<void> _confirm() async {
    setState(() => _busy = true);
    if (widget.onDone != null) {
      await UiLang.set(_pick); // 앱 전체가 새 언어로 다시 그려진다
      widget.onDone!();
    } else {
      Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
      await UiLang.set(_pick);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.washi,
      appBar: widget.onDone == null ? AppBar(title: Text(tr('화면 언어'))) : null,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 20),
            // 아직 언어를 모르므로 두 말로 적는다
            const Text('언어를 골라 주세요', style: TextStyle(color: AppColors.sumi, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Choose your language', style: TextStyle(color: AppColors.muted, fontSize: 15)),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                children: [
                  for (final (code, name, _) in UiLang.langs)
                    Card(
                      elevation: 0,
                      color: code == _pick ? AppColors.beni.withValues(alpha: 0.08) : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: code == _pick ? AppColors.beni : AppColors.line, width: code == _pick ? 2 : 1),
                      ),
                      child: ListTile(
                        key: ValueKey('ui-lang-$code'),
                        title: Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        trailing: code == _pick ? const Icon(Icons.check_circle_rounded, color: AppColors.beni) : null,
                        onTap: () => setState(() => _pick = code),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  key: const ValueKey('ui-lang-ok'),
                  onPressed: _busy ? null : _confirm,
                  child: Text(_busy ? '…' : 'OK · ${UiLang.nameOf(_pick)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
