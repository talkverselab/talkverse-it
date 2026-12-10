import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/l10n.dart';

void main() {
  test('영어 화면: 1 일 때만 단수', () {
    final old = UiLang.code;
    UiLang.code = 'en';
    // 번역이 없어 템플릿이 그대로 나오는 경우를 흉내 — 영어 원문 템플릿으로 확인
    expect(trf('{0} episodes · {1} passed', [1, 0]), '1 episode · 0 passed');
    expect(trf('{0} episodes · {1} passed', [11, 1]), '11 episodes · 1 passed');
    expect(trf('{0} episodes', [21]), '21 episodes');
    expect(trf('Start with {0}/{1} episodes', [1, 1]), 'Start with 1/1 episodes');
    expect(trf('{0} sessions done', [1]), '1 session done');
    UiLang.code = 'fr';
    expect(trf('{0} episodes', [1]), '1 episodes');
    UiLang.code = old;
  });
}
