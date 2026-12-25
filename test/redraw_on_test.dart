import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/embed.dart';

String _word = '뜻';

class _Word extends StatelessWidget {
  const _Word();
  @override
  Widget build(BuildContext context) => Text(_word);
}

void main() {
  testWidgets('뜻풀이가 늦게 와도 열린 화면·쓰던 글은 그대로, 글자만 바뀐다', (t) async {
    final rev = ValueNotifier(0);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(RedrawOn(signal: rev, child: MaterialApp(navigatorKey: nav, home: const Text('홈'))));
    nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Column(children: [_Word(), TextField()]))));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'abc');
    _word = 'meaning';
    rev.value++;
    await t.pump();
    expect(find.text('meaning'), findsOneWidget); // const 위젯도 다시 그려진다
    expect(find.text('abc'), findsOneWidget);
    expect(find.text('홈'), findsNothing);
    expect(nav.currentState!.canPop(), isTrue);
    expect(t.takeException(), isNull);
  });
}
