import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/core/ui_lang.dart';
import 'package:italian_universe/services/chunk_index_service.dart';

/// 뜻으로 찾기 — 한국어뿐 아니라 화면 언어로 적어도 찾는다(uk 요청 12-26).
void main() {
  tearDown(() => UiLang.setForTest('ko', const {}));

  test('화면 언어의 뜻·한국어 뜻·이탈리아어로 모두 찾는다', () {
    final svc = ChunkIndexService.instance
      ..addForTest(const IndexedSentence('Ho fame.', '오 파메', "I'm hungry.", '회화', 'female', rawKo: '배고파.'))
      ..addForTest(const IndexedSentence('Sono stanca.', '쏘노 스땅까', '疲れた。', '회화', 'female', rawKo: '피곤해.'));
    UiLang.setForTest('en', const {});
    expect(svc.search('HUNGRY').single.sentences.single.tl, 'Ho fame.');
    expect(svc.search('배고파').single.sentences.single.tl, 'Ho fame.');
    expect(svc.search('fame').first.chunk, 'fame');
    UiLang.setForTest('ja', const {});
    expect(svc.search('疲').single.sentences.single.tl, 'Sono stanca.');
    expect(svc.search('zzz'), isEmpty);
  });
}
