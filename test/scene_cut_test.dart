import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/services/art_service.dart';

/// 회화 그림이 대사보다 앞서가지 않는다(uk 공용 규칙 12-26).
void main() {
  List<int> cuts(int total, int c) => [for (var t = 1; t <= total; t++) ArtService.cutNo(t, total, c)];

  test('줄을 컷 수로 고르게 나눈다', () {
    expect(cuts(8, 4), [1, 1, 2, 2, 3, 3, 4, 4]);
    expect(cuts(10, 4), [1, 1, 1, 2, 2, 3, 3, 3, 4, 4]);
    expect(cuts(12, 4), [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4]);
    expect(cuts(14, 4), [1, 1, 1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4]);
    expect(cuts(14, 7), [for (var t = 1; t <= 14; t++) (t + 1) ~/ 2]);
  });

  test('뒤쪽 그림이 없는 편은 두 줄에 한 컷, 그림이 다 들어오면 고르게 나눈 것과 같다', () {
    List<String?> pick(int c, bool two) =>
        [for (var t = 1; t <= 14; t++) ArtService.pickCut({for (var i = 1; i <= c; i++) i: '$i'}, t, 14, twoLines: two)];
    expect(pick(4, true).join(), '11223344444444');
    expect(pick(7, true), pick(7, false));
  });

  test('빠진 컷은 가장 가까운 컷, 그림이 없으면 null', () {
    expect(ArtService.pickCut({1: 'a', 2: 'b', 4: 'd'}, 5, 8), 'b');
    expect(ArtService.pickCut({4: 'd', 1: 'a'}, 8, 8), 'd');
    expect(ArtService.pickCut(const {}, 1, 8), isNull);
  });
}
