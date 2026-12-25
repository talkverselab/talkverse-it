// 토크버스 필수 회화(12-14 uk): 편 파일의 series 태그만 보고 맨 위 묶음 줄에 모인다 — 태그를 빼면 원래 주제 줄로 내려간다.
import 'package:flutter_test/flutter_test.dart';
import 'package:italian_universe/services/dialogue_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('필수 회화 10편은 series 로 맨 위 묶음, 주제 줄에서는 빠진다', () async {
    final svc = DialogueService.instance;
    await svc.ensureLoaded();
    expect(svc.seriesNames, ['토크버스 필수 회화']);
    final tv = svc.seriesList('토크버스 필수 회화');
    expect(tv.map((d) => d.id), ['tv_01', 'tv_02', 'tv_03', 'tv_04', 'tv_05', 'tv_06', 'tv_07', 'tv_08', 'tv_09', 'tv_10']);
    expect(svc.list(region: 'R1', island: 'survival').any((d) => d.id.startsWith('tv_')), isFalse);
  });

  test('series 를 뺀 편 자료는 태그 없음(주제 줄로)', () {
    Map<String, dynamic> j(String? s) => {
          'id': 'x1', 'region': 'R1', 'island': 'life', 'title': 't', 'speakers': {'A': '{name}', 'B': 'Giulia'},
          if (s != null) 'series': s,
          'turns': [
            {'num': 1, 'speaker': 'B', 'it': 'Ciao!', 'ko': '안녕!'}
          ],
        };
    expect(Dialogue.fromJson(j('토크버스 필수 회화')).series, '토크버스 필수 회화');
    expect(Dialogue.fromJson(j(null)).series, isNull);
    expect(Dialogue.fromJson(j('  ')).series, isNull);
  });
}
