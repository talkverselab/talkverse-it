import 'package:flutter/material.dart';

import '../core/l10n.dart';

/// 진행 중인 문제·시험 화면을 뒤로 가기(제스처·버튼)로 나갈 때 한 번 묻는다(외부 리뷰 12-13).
/// [active] 가 false 면(시작 전·끝난 뒤) 그냥 나간다.
class ConfirmLeave extends StatelessWidget {
  final bool active;
  final Widget child;
  const ConfirmLeave({super.key, required this.active, required this.child});

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !active,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final nav = Navigator.of(context);
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              content: Text(tr('그만두면 지금까지 푼 것은 저장되지 않아요. 나갈까요?')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('계속하기'))),
                TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('나가기'))),
              ],
            ),
          );
          if (ok == true && nav.mounted) nav.pop();
        },
        child: child,
      );
}
