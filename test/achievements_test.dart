import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/services/achievements.dart';

void main() {
  test('연속 일수: 오늘이나 어제까지 이어진 날만 센다', () {
    final now = DateTime(2026, 12, 3, 15);
    expect(Achieve.streakOf({'2026-12-03', '2026-12-02', '2026-12-01'}, now), 3);
    expect(Achieve.streakOf({'2026-12-02', '2026-12-01'}, now), 2);
    expect(Achieve.streakOf({'2026-12-01'}, now), 0);
    expect(Achieve.streakOf({}, now), 0);
  });

  test('달성률: 갈래마다 같은 무게, 다 하면 완료', () {
    const s = AchSnapshot([AchArea('a', '', 'A', 5, 10, ''), AchArea('b', '', 'B', 10, 10, ''), AchArea('c', '', 'C', 0, 0, '')], [AchBadge('x', '', '', '', true), AchBadge('y', '', '', '', false)], 0, 0);
    expect(s.overall, 50);
    expect(s.areas[1].complete, isTrue);
    expect(s.areas[2].complete, isFalse);
    expect(s.earned, 1);
  });
}
